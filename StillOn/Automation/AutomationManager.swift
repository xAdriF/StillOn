import Foundation
import Observation

/// Owns manual protection and timers. Agents are observed for information only;
/// nothing engages or releases protection automatically.
@MainActor
@Observable
final class AutomationManager {
    /// The last state the user asked for while an operation is still in flight.
    /// The switch follows this so rapid taps never look stuck.
    private(set) var requestedProtection: Bool?
    /// Absolute end of the current timer, if any.
    private(set) var timerDeadline: Date?
    private(set) var lastEvaluation = "Starting…"
    private(set) var lastError: String?

    /// Set when the user asks for protection but a safety limit blocks it. The
    /// popover surfaces this prominently so the switch never looks broken.
    private(set) var protectionBlockedReason: String?

    private let settings: SettingsStore
    private let powerManager: PowerManager
    private let safety: SafetyManager
    private let notifications: NotificationService
    private let diagnostics: DiagnosticLog

    private var loopTask: Task<Void, Never>?
    private var pendingProtection: Bool?
    private var isApplying = false
    private var engagedSince: Date?
    private var lastNotifiedState: ProtectionState = .inactive

    init(settings: SettingsStore,
         powerManager: PowerManager,
         safety: SafetyManager,
         notifications: NotificationService,
         diagnostics: DiagnosticLog) {
        self.settings = settings
        self.powerManager = powerManager
        self.safety = safety
        self.notifications = notifications
        self.diagnostics = diagnostics
    }

    var isProtecting: Bool { powerManager.snapshot.isProtecting }
    var state: ProtectionState { powerManager.snapshot.state }
    var isTimerActive: Bool { timerDeadline != nil }

    // MARK: - Lifecycle

    func start() {
        guard loopTask == nil else { return }
        if let deadline = settings.timerDeadline {
            if deadline > Date() {
                timerDeadline = deadline
                powerManager.setAutoReleaseDeadline(deadline)
                // Resume the timer the user started before relaunching.
                requestProtection(true)
            } else {
                settings.timerDeadline = nil
            }
        }
        updateLoop()
        if needsEvaluationLoop {
            Task { [weak self] in await self?.evaluate() }
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
    }

    private var needsEvaluationLoop: Bool {
        powerManager.snapshot.isProtecting || timerDeadline != nil
    }

    /// Starts the safety/timer loop only when there is something to watch, and
    /// stops it completely when protection is off.
    private func updateLoop() {
        if needsEvaluationLoop {
            guard loopTask == nil else { return }
            loopTask = Task { [weak self] in
                while !Task.isCancelled {
                    await self?.evaluate()
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                }
            }
        } else {
            loopTask?.cancel()
            loopTask = nil
        }
    }

    /// A setting left behind by a previous session is always restored: nothing
    /// engages automatically anymore.
    func adoptRecoveredSession() async {
        guard powerManager.recoveredSession != nil else { return }
        if timerDeadline != nil {
            // A timer survived the relaunch: keep the setting it owns.
            requestProtection(true)
            return
        }
        diagnostics.info("Power", "Restoring a sleep setting left by a previous session")
        await powerManager.disengage(reason: "recovered session")
    }

    // MARK: - User requests (serialized, last value wins)

    /// Records the user's intent and processes requests strictly one at a time.
    /// Toggling quickly can never interleave two power operations.
    func requestProtection(_ enabled: Bool) {
        pendingProtection = enabled
        requestedProtection = enabled
        Task { await drainRequests() }
    }

    private func drainRequests() async {
        guard !isApplying else { return }
        isApplying = true
        defer { isApplying = false }
        while let target = pendingProtection {
            pendingProtection = nil
            requestedProtection = target
            await applyProtection(target)
        }
        requestedProtection = nil
    }

    private func applyProtection(_ enabled: Bool) async {
        if enabled {
            let decision = safety.evaluate(settings: settings, isEngaged: false)
            guard decision.isAllowed else {
                lastError = decision.blockReason
                lastEvaluation = decision.blockReason ?? "Blocked by safety"
                protectionBlockedReason = decision.blockReason
                notifyOnce(.attentionRequired,
                           title: String(localized: "Protection stopped"),
                           body: decision.blockReason ?? String(localized: "Protection stopped."))
                clearTimer()
                return
            }
            protectionBlockedReason = nil
            await engage(allowAuthorization: settings.closedLidConsentGiven)
            // A timer without protection would show a misleading countdown.
            if !powerManager.snapshot.isProtecting { clearTimer() }
            lastEvaluation = "On by the user"
        } else {
            protectionBlockedReason = nil
            clearTimer()
            engagedSince = nil
            await powerManager.disengage(reason: "turned off by the user")
            lastEvaluation = "Off by the user"
        }
        updateLoop()
    }

    // MARK: - Timer

    func startTimer(minutes: Int) async {
        let minutes = min(max(minutes, 1), 1_440)
        settings.timerMinutes = minutes
        let deadline = Date().addingTimeInterval(TimeInterval(minutes * 60))
        timerDeadline = deadline
        settings.timerDeadline = deadline
        powerManager.setAutoReleaseDeadline(deadline)
        requestProtection(true)
        updateLoop()
        lastEvaluation = "Timer · \(Self.describe(minutes: minutes))"
    }

    /// Removes the timer but leaves protection as it is.
    func clearTimer() {
        timerDeadline = nil
        settings.timerDeadline = nil
        powerManager.setAutoReleaseDeadline(nil)
        updateLoop()
    }

    static func describe(minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60
        let remainder = minutes % 60
        return remainder == 0 ? "\(hours) h" : "\(hours) h \(remainder) min"
    }

    #if DEBUG
    /// Short timer used by the automated verification run.
    func debugStartTimer(seconds: Int) async {
        let deadline = Date().addingTimeInterval(TimeInterval(seconds))
        timerDeadline = deadline
        powerManager.setAutoReleaseDeadline(deadline)
        requestProtection(true)
        lastEvaluation = "Debug timer \(seconds)s"
    }
    #endif

    func stopProtection(reason: String) async {
        clearTimer()
        engagedSince = nil
        requestProtection(false)
        lastEvaluation = reason
    }

    func settingsDidChange() async {
        await evaluate()
    }

    // MARK: - Evaluation

    private func evaluate() async {
        let safetyDecision = safety.evaluate(settings: settings,
                                             isEngaged: powerManager.snapshot.isProtecting)

        if case .stop(let reason) = safetyDecision, powerManager.snapshot.isProtecting {
            diagnostics.warning("Safety", reason)
            await powerManager.disengage(reason: reason)
            notifyOnce(.attentionRequired, title: String(localized: "Protection stopped"), body: reason)
            clearTimer()
            engagedSince = nil
            requestedProtection = nil
            lastEvaluation = reason
            return
        }

        if settings.maxProtectionMinutes > 0,
           let engagedSince,
           Date().timeIntervalSince(engagedSince) > TimeInterval(settings.maxProtectionMinutes * 60) {
            let message = String(localized: "Maximum protection duration reached (\(settings.maxProtectionMinutes) min).")
            diagnostics.info("Automation", message)
            await powerManager.disengage(reason: message)
            notifyOnce(.inactive, title: String(localized: "Protection ended"), body: message)
            clearTimer()
            self.engagedSince = nil
            requestedProtection = nil
            lastEvaluation = message
            return
        }

        guard let deadline = timerDeadline else { return }
        if Date() >= deadline {
            clearTimer()
            await powerManager.disengage(reason: "timer finished")
            notifyOnce(.inactive, title: String(localized: "Timer finished"),
                       body: String(localized: "Normal sleep settings restored."))
            requestedProtection = nil
            engagedSince = nil
            lastEvaluation = "Timer finished"
        } else {
            powerManager.setAutoReleaseDeadline(deadline)
        }
        updateLoop()
    }

    // MARK: - Engagement

    private func engage(allowAuthorization: Bool) async {
        let snapshot = powerManager.snapshot

        var canAttemptLid = false
        switch powerManager.capability {
        case .ready: canAttemptLid = true
        case .needsInstall where allowAuthorization: canAttemptLid = true
        default: canAttemptLid = false
        }

        if snapshot.isProtecting {
            // Only re-engage to upgrade limited protection to closed-lid.
            guard canAttemptLid, !snapshot.levels.contains(.preventLidSleep) else { return }
        }
        var levels: ProtectionLevels = [.preventIdleSleep]
        if canAttemptLid { levels.insert(.preventLidSleep) }

        if engagedSince == nil { engagedSince = Date() }
        let before = powerManager.snapshot.state
        let result = await powerManager.engage(levels: levels, allowAuthorization: allowAuthorization)

        switch result.state {
        case .active:
            if before != .active {
                notifyOnce(.active, title: String(localized: "StillOn is active"),
                           body: String(localized: "Your Mac stays awake until you turn it off or the timer ends."))
            }
        case .limitedSupport:
            if before != .limitedSupport {
                notifyOnce(.limitedSupport, title: String(localized: "Limited protection"), body: result.detail)
            }
        case .error:
            lastError = result.detail
            notifyOnce(.error, title: String(localized: "StillOn could not start"), body: result.detail)
        default:
            break
        }
    }

    private func notifyOnce(_ state: ProtectionState, title: String, body: String) {
        guard settings.notificationsEnabled, lastNotifiedState != state else { return }
        lastNotifiedState = state
        notifications.post(title: title, body: body, identifier: state.rawValue)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if self.lastNotifiedState == state { self.lastNotifiedState = .inactive }
        }
    }
}
