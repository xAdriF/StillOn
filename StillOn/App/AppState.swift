import Foundation
import Observation
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general
    case agents
    case power
    case appearance
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .agents: "Agents"
        case .power: "Power"
        case .appearance: "Appearance"
        case .about: "About"
        }
    }

    var symbolName: String {
        switch self {
        case .general: "gearshape"
        case .agents: "cpu"
        case .power: "bolt"
        case .appearance: "paintbrush"
        case .about: "info.circle"
        }
    }
}

/// Composition root. Owns every long-lived service and exposes the small set of
/// actions the UI performs.
@MainActor
@Observable
final class AppState {
    let settings: SettingsStore
    let diagnostics: DiagnosticLog
    let powerSource: PowerSourceMonitor
    let powerManager: PowerManager
    let monitor: AgentMonitor
    let notifications: NotificationService
    let safety: SafetyManager
    let automation: AutomationManager
    let launchAtLogin: LaunchAtLoginManager

    private var activeUISurfaces = 0
    var isBootstrapped = false
    var isShowingOnboarding: Bool
    var settingsTab: SettingsTab = .general
    private(set) var lastError: String?

    init(settings: SettingsStore? = nil) {
        let settings = settings ?? SettingsStore()
        self.settings = settings
        self.diagnostics = DiagnosticLog()
        self.powerSource = PowerSourceMonitor()
        self.powerManager = PowerManager()
        self.monitor = AgentMonitor(settings: settings)
        self.notifications = NotificationService()
        self.safety = SafetyManager(power: powerSource)
        self.launchAtLogin = LaunchAtLoginManager()
        self.automation = AutomationManager(settings: settings,
                                            powerManager: powerManager,
                                            safety: safety,
                                            notifications: notifications,
                                            diagnostics: diagnostics,
                                            monitor: monitor)
        self.isShowingOnboarding = !settings.hasCompletedOnboarding
    }

    // MARK: - Lifecycle

    func bootstrap() async {
        guard !isBootstrapped else { return }
        AppInfo.prepareDirectories()
        notifications.configure()
        powerSource.start()
        observeProtectionForPolling()
        await powerManager.prepare()
        // Hooks written by a build that no longer exists fail on every agent
        // event; point them back at a binary that is there.
        if !AppInfo.isRunningTests {
            for provider in HookInstallation.repairBrokenHooks() {
                diagnostics.info("Agents", "Repaired the \(provider.key) hook (its binary was missing)")
            }
        }
        monitor.start()
        await monitor.scanNow()
        _ = safety.evaluate(settings: settings, isEngaged: false)

        // Ask only after the user has been through onboarding, so the first
        // launch is not interrupted by a system permission prompt.
        if settings.notificationsEnabled, settings.hasCompletedOnboarding {
            notifications.requestAuthorizationIfNeeded()
        }

        launchAtLogin.refresh()
        automation.start()
        await automation.adoptRecoveredSession()

        if powerManager.recoveredSession == nil, !settings.hasCompletedOnboarding {
            isShowingOnboarding = true
        }

        if let error = powerManager.snapshot.lastError {
            lastError = error
        }
        isBootstrapped = true
        diagnostics.info("App", "Started \(AppInfo.versionDisplay)")
    }

    /// Called when a StillOn window or the popover becomes visible.
    func uiDidAppear() {
        activeUISurfaces += 1
        guard activeUISurfaces == 1 else { return }
        powerSource.refresh()
        updatePowerPolling()
        monitor.setForeground(true)
    }

    func uiDidDisappear() {
        activeUISurfaces = max(0, activeUISurfaces - 1)
        guard activeUISurfaces == 0 else { return }
        monitor.setForeground(false)
        updatePowerPolling()
    }

    /// Battery polling is only needed while something can display it, or while
    /// a safety limit is being enforced. Otherwise there is no timer at all.
    private func updatePowerPolling() {
        powerSource.setActivePolling(activeUISurfaces > 0 || powerManager.snapshot.isProtecting)
    }

    private func observeProtectionForPolling() {
        withObservationTracking {
            _ = powerManager.snapshot.state
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.updatePowerPolling()
                self.observeProtectionForPolling()
            }
        }
    }

    func shutdown() async {
        automation.stop()
        monitor.stop()
        await powerManager.shutdown()
        powerSource.stop()
    }

    /// Best-effort synchronous cleanup used by termination paths that cannot
    /// await (logout, forced termination).
    func prepareForForcedTermination() {
        automation.stop()
        monitor.stop()
        powerManager.prepareForForcedTermination()
    }

    /// Called after the Mac wakes or the user session becomes active. Re-checks
    /// the machine instead of trusting pre-sleep state.
    func handleWake() async {
        powerSource.refresh()
        if powerManager.snapshot.isProtecting {
            await powerManager.revalidate(allowAuthorization: false)
        } else {
            await powerManager.prepare()
        }
        await automation.settingsDidChange()
        diagnostics.info("App", "Revalidated after wake")
    }

    // MARK: - Actions

    /// Synchronous by design: the request is queued and the switch follows it,
    /// so rapid taps can never deadlock.
    func setProtection(_ enabled: Bool) {
        automation.requestProtection(enabled)
    }

    func startTimer(_ preset: ProtectionTimerPreset) async {
        await automation.startTimer(minutes: preset.rawValue)
    }

    /// Start a timer with an arbitrary length, in minutes.
    func startTimer(minutes: Int) async {
        await automation.startTimer(minutes: minutes)
    }

    /// Installs the privileged helper after an explicit user confirmation.
    func installClosedLidSupport() async -> String {
        do {
            let channel = try await powerManager.helper.install()
            settings.closedLidConsentGiven = true
            diagnostics.info("Power", "Closed-lid helper ready via \(channel.rawValue)")
            powerManager.syncCapability()
            _ = await powerManager.revalidate(allowAuthorization: false)
            await automation.settingsDidChange()
            return String(localized: "Closed-lid support is ready.")
        } catch {
            diagnostics.error("Power", error.localizedDescription)
            return error.localizedDescription
        }
    }

    func uninstallHelper() async -> Bool {
        await automation.stopProtection(reason: "helper uninstall")
        let ok = await powerManager.helper.uninstall()
        powerManager.syncCapability()
        diagnostics.info("Power", ok ? "Privileged helper removed" : "Privileged helper removal failed")
        return ok
    }

    /// Manual recovery for a stale or third-party SleepDisabled value.
    func restoreSleepSetting() async {
        let restored = await powerManager.forceRestoreSleepSetting()
        if restored {
            powerManager.syncCapability()
            await automation.stopProtection(reason: "sleep setting restored")
            diagnostics.info("Power", "SleepDisabled restored to the previous value")
        } else {
            diagnostics.error("Power", "Could not restore SleepDisabled")
        }
    }

    func installHooks(for provider: AgentProviderID) -> String {
        do {
            let message = try monitor.installHooks(for: provider)
            diagnostics.info("Agents", message)
            return message
        } catch {
            diagnostics.error("Agents", error.localizedDescription)
            return error.localizedDescription
        }
    }

    func uninstallHooks(for provider: AgentProviderID) {
        do {
            try monitor.uninstallHooks(for: provider)
            diagnostics.info("Agents", "Removed integration for \(provider.key)")
        } catch {
            diagnostics.error("Agents", error.localizedDescription)
        }
    }

    func requestNotificationPermissionIfNeeded() {
        guard settings.notificationsEnabled else { return }
        notifications.requestAuthorizationIfNeeded()
    }

    func resetPermissionsAndSettings() async {
        await automation.stopProtection(reason: "settings reset")
        _ = await uninstallHelper()
        settings.resetAll()
        isShowingOnboarding = true
    }

    // MARK: - Derived text

    var mainControlSubtitle: String {
        switch powerManager.snapshot.state {
        case .active:
            return String(localized: "Your Mac stays awake with the lid closed.")
        case .limitedSupport:
            return String(localized: "Idle sleep is blocked. Closing the lid will still sleep this Mac.")
        case .activating:
            return String(localized: "Verifying power settings…")
        case .unsupported:
            return String(localized: "This Mac cannot stay awake with the lid closed.")
        case .attentionRequired:
            return powerManager.snapshot.detail
        case .error:
            return powerManager.snapshot.lastError ?? String(localized: "Protection could not be enabled.")
        case .inactive:
            if automation.isTimerActive {
                return String(localized: "The timer is set. Turn the switch on to start.")
            }
            if powerManager.capability.isReady {
                return String(localized: "Turn it on to keep this Mac awake, even with the lid closed.")
            }
            return String(localized: "Turn it on to prevent idle sleep while your agents work.")
        }
    }

    var closedLidBadge: (text: String, tone: StatusTone) {
        switch powerManager.capability {
        case .ready:
            return (String(localized: "Lid ready"), .positive)
        case .needsInstall:
            return (String(localized: "Closed lid needs setup"), .attention)
        case .unavailable:
            return (String(localized: "Closed lid unavailable"), .neutral)
        case .failed:
            return (String(localized: "Closed lid unavailable"), .negative)
        }
    }

    var idleBadge: (text: String, tone: StatusTone) {
        powerManager.snapshot.idleAssertionHeld
            ? (String(localized: "Idle sleep blocked"), .positive)
            : (String(localized: "Idle sleep normal"), .neutral)
    }

    var statusTone: StatusTone {
        switch powerManager.snapshot.state {
        case .active: .positive
        case .limitedSupport, .attentionRequired: .attention
        case .error, .unsupported: .negative
        case .inactive, .activating: .neutral
        }
    }

    var protectionState: ProtectionState { powerManager.snapshot.state }

    var busyAgentCount: Int { monitor.busyAgents.count }

    var batteryLine: String {
        let status = powerSource.status
        var parts: [String] = []
        if let percentage = status.percentage { parts.append("\(percentage)%") }
        if let minutes = status.timeRemainingMinutes, status.hasBattery {
            let hours = minutes / 60
            let remainder = minutes % 60
            parts.append(hours > 0
                         ? String(localized: "\(hours) h \(remainder) min")
                         : String(localized: "\(remainder) min"))
        }
        parts.append(status.isOnAC
                     ? (status.isCharging ? String(localized: "Charging") : String(localized: "Power adapter"))
                     : String(localized: "Battery"))
        return parts.joined(separator: " · ")
    }

    var safetyWarnings: [String] {
        var warnings = safety.warnings
        // If safety is the reason nothing is protecting while an agent runs,
        // say it in the popover instead of leaving the switch looking idle.
        // The blocked banner already explains it; don't say it twice.
        if let reason = safety.blockedReason,
           !powerManager.snapshot.isProtecting,
           protectionBlockedBanner == nil,
           !warnings.contains(reason) {
            warnings.insert(reason, at: 0)
        }
        return warnings
    }

    /// Non-warning information shown under the battery line. A running timer is
    /// already shown in that row, so it is not repeated here.
    var protectionNote: String? {
        guard powerManager.snapshot.isProtecting else { return nil }
        if let end = automation.agentFinishDeadline {
            let time = end.formatted(date: .omitted, time: .shortened)
            return String(localized: "Your agents finished. Turning off at \(time).")
        }
        if automation.isWatchingAgents {
            return String(localized: "Turns off \(settings.agentFinishGraceMinutes) min after your agents finish.")
        }
        if powerManager.snapshot.autoReleaseAt != nil { return nil }
        if settings.maxProtectionMinutes > 0 {
            return String(localized: "Maximum session \(settings.maxProtectionMinutes) min.")
        }
        return nil
    }

    /// Prominent, actionable guidance shown when the user tries to start
    /// protection but a safety limit blocks it. Mirrors `SafetyPolicy` so the
    /// message is always accurate for the current conditions, and returns nil
    /// once the block is resolved (for example, the charger is plugged in).
    var protectionBlockedBanner: (title: String, message: String, showsSettings: Bool)? {
        guard automation.protectionBlockedReason != nil,
              !powerManager.snapshot.isProtecting,
              powerManager.snapshot.state != .activating else { return nil }

        let status = powerSource.status
        let guidance = Self.blockedGuidance(isOnAC: status.isOnAC,
                                            isCharging: status.isCharging,
                                            batteryPercent: status.percentage,
                                            requirePowerAdapter: settings.requirePowerAdapter,
                                            allowOnBattery: settings.allowOnBattery,
                                            batteryFloor: settings.batteryFloor,
                                            thermalCritical: status.thermalState == .critical)
        switch guidance {
        case .connectAdapter:
            return (String(localized: "Protection is off"),
                    String(localized: "Connect a power adapter to keep this Mac awake."),
                    false)
        case .batteryBelowFloorConnectCharger:
            return (String(localized: "Battery is low"),
                    String(localized: "Connect a power adapter to keep this Mac awake."),
                    false)
        case .batteryBelowFloor:
            return (String(localized: "Battery is low"),
                    String(localized: "Charge above the battery floor or connect the charger."),
                    false)
        case .allowBattery:
            return (String(localized: "Protection is off"),
                    String(localized: "Turn on “Allow protection on battery” in Settings ▸ Power, or connect the charger."),
                    true)
        case .tooHot:
            return (String(localized: "The Mac is too hot"),
                    String(localized: "Let the Mac cool down, then try again."),
                    false)
        case nil:
            // The block was resolved (conditions changed); hide the banner.
            return nil
        }
    }

    enum BlockedGuidance: Equatable {
        case connectAdapter
        /// Below the floor with battery protection off: only the charger helps.
        case batteryBelowFloorConnectCharger
        case batteryBelowFloor
        case allowBattery
        case tooHot
    }

    /// Picks the advice that actually unblocks protection. The battery floor
    /// is checked before the battery switch: turning the switch on would not
    /// help while the battery is below the floor.
    nonisolated static func blockedGuidance(isOnAC: Bool,
                                isCharging: Bool,
                                batteryPercent: Int?,
                                requirePowerAdapter: Bool,
                                allowOnBattery: Bool,
                                batteryFloor: Int,
                                thermalCritical: Bool) -> BlockedGuidance? {
        if !isOnAC {
            if requirePowerAdapter { return .connectAdapter }
            let belowFloor = batteryPercent.map { $0 <= batteryFloor && !isCharging } ?? false
            if belowFloor { return allowOnBattery ? .batteryBelowFloor : .batteryBelowFloorConnectCharger }
            if !allowOnBattery { return .allowBattery }
        }
        if thermalCritical { return .tooHot }
        return nil
    }
}
