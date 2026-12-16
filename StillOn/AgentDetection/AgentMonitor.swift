import Foundation
import Observation

/// Supervises all agent integrations and publishes a single ordered list for
/// the UI and the automation engine.
@MainActor
@Observable
final class AgentMonitor {
    private(set) var summaries: [AgentSummary] = []
    private(set) var lastScan: Date?
    /// When a hook last reported work. A task can start and end between two
    /// scans, so it never shows up as busy.
    private(set) var lastWorkAt: Date?
    private(set) var isScanning = false

    private var settings: SettingsStore?
    private var scanTask: Task<Void, Never>?
    private var housekeepingTask: Task<Void, Never>?
    private var isForeground = false
    /// Scans in the background too, slowly, while something depends on knowing
    /// when the agents finish (see `AgentFinishWatcher`).
    private var isBackgroundWatching = false
    private var previousCPU: [Int32: (date: Date, cpu: UInt64)] = [:]
    /// Exponential moving average per PID, so a single scheduling spike does not
    /// count as work.
    private var smoothedCPU: [Int32: Double] = [:]
    private var hookSessions: [String: HookSession] = [:]
    private var installedKeys: Set<String> = []
    private var hookInstalledKeys: Set<String> = []
    private var lastInstallRefresh = Date.distantPast
    private let eventStore = HookEventStore()
    private let scanner = ProcessScanner()

    private struct HookSession {
        var providerID: AgentProviderID
        var session: String
        var state: AgentState
        var lastEvent: String
        var lastEventAt: Date
        var startedAt: Date
    }

    init(settings: SettingsStore) {
        self.settings = settings
    }

    var busyAgents: [AgentSummary] {
        summaries.filter { $0.isEnabled && $0.state.requiresProtection }
    }

    var hasBusyAgent: Bool { !busyAgents.isEmpty }

    func start() {
        AppInfo.prepareDirectories()
        eventStore.purgeOlderThan(3 * 3600)
        refreshInstallations(force: true)
        startHousekeeping()
    }

    func stop() {
        isBackgroundWatching = false
        scanTask?.cancel()
        scanTask = nil
        housekeepingTask?.cancel()
        housekeepingTask = nil
    }

    /// Process scanning only runs while a StillOn window is visible. With the
    /// popover closed there is nothing to display, so the app stays idle.
    func setForeground(_ active: Bool) {
        guard active != isForeground else { return }
        isForeground = active
        scanTask?.cancel()
        scanTask = nil
        housekeepingTask?.cancel()
        housekeepingTask = nil

        if active {
            refreshInstallations(force: true)
            startScanLoop(interval: 2_500_000_000)
            Task { [weak self] in await self?.scan() }
        } else if isBackgroundWatching {
            startScanLoop(interval: Self.backgroundScanInterval)
        } else {
            startHousekeeping()
        }
    }

    /// Fifteen seconds is plenty to notice that an agent stopped, and cheap
    /// enough to run for hours with the popover closed.
    static let backgroundScanInterval: UInt64 = 15_000_000_000

    /// Keeps scanning with the popover closed. Idempotent.
    func setBackgroundWatch(_ active: Bool) {
        guard active != isBackgroundWatching else { return }
        isBackgroundWatching = active
        guard !isForeground else { return }
        scanTask?.cancel()
        scanTask = nil
        housekeepingTask?.cancel()
        housekeepingTask = nil
        if active {
            startScanLoop(interval: Self.backgroundScanInterval)
        } else {
            startHousekeeping()
        }
    }

    private func startScanLoop(interval: UInt64) {
        scanTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.scan()
                try? await Task.sleep(nanoseconds: interval)
            }
        }
    }

    /// One very cheap wake-up every thirty minutes to discard stale hook files.
    private func startHousekeeping() {
        housekeepingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_800_000_000_000)
                if Task.isCancelled { return }
                self?.eventStore.purgeOlderThan(3 * 3600)
            }
        }
    }

    func scanNow() async {
        await scan()
    }

    // MARK: - Scanning

    private func scan() async {
        guard let settings, !isScanning else { return }
        isScanning = true
        defer { isScanning = false }

        if Date().timeIntervalSince(lastInstallRefresh) > 60 {
            refreshInstallations(force: false)
        }

        let descriptors = ProviderRegistry.all(custom: settings.customAgents)
        let scanner = self.scanner
        let processes = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: scanner.scan(descriptors: descriptors))
            }
        }

        let now = Date()
        ingestHooks(now: now)

        // CPU deltas with exponential smoothing.
        var currentCPU: [Int32: (date: Date, cpu: UInt64)] = [:]
        var cpuPercentByPID: [Int32: Double] = [:]
        var nextSmoothed: [Int32: Double] = [:]
        for process in processes {
            currentCPU[process.pid] = (now, process.cpuTimeNanoseconds)
            var smoothed = smoothedCPU[process.pid] ?? 0
            if let previous = previousCPU[process.pid] {
                let elapsed = now.timeIntervalSince(previous.date)
                if elapsed > 0.4 {
                    let delta = Double(process.cpuTimeNanoseconds &- min(process.cpuTimeNanoseconds, previous.cpu))
                    let raw = max(0, delta / (elapsed * 1_000_000_000) * 100)
                    smoothed = smoothed * 0.6 + raw * 0.4
                }
            }
            nextSmoothed[process.pid] = smoothed
            cpuPercentByPID[process.pid] = smoothed
        }
        previousCPU = currentCPU
        smoothedCPU = nextSmoothed

        var newSummaries: [AgentSummary] = []
        for descriptor in descriptors {
            let providerProcesses = processes.filter { $0.providerKey == descriptor.key }
            let enabled = settings.isProviderEnabled(descriptor.id)
            let installed = installedKeys.contains(descriptor.key)
            let hooksInstalled = hookInstalledKeys.contains(descriptor.key)

            let cpu = providerProcesses.compactMap { cpuPercentByPID[$0.pid] }.max() ?? 0
            let earliestStart = providerProcesses.compactMap(\.startedAt).min()
            let processAge = earliestStart.map { now.timeIntervalSince($0) } ?? 0

            let signal = hookSignal(for: descriptor.id, now: now)
            let resolution = AgentActivityResolver.resolve(AgentActivityInput(
                enabled: enabled,
                installed: installed,
                hooksInstalled: hooksInstalled,
                hasProcess: !providerProcesses.isEmpty,
                processCount: providerProcesses.count,
                cpuPercent: cpu,
                processAge: processAge,
                hook: signal
            ))

            let startedAt: Date? = {
                if let sessionStart = signal?.startedAt { return sessionStart }
                guard resolution.state.requiresProtection else { return nil }
                return earliestStart ?? signal?.startedAt
            }()

            newSummaries.append(AgentSummary(
                descriptor: descriptor,
                state: resolution.state,
                evidence: resolution.evidence,
                confidence: resolution.confidence,
                sessions: max(providerProcesses.count, signal?.sessionCount ?? 0),
                startedAt: startedAt,
                activity: min(cpu, 100),
                detail: resolution.detail,
                isEnabled: enabled,
                installed: installed,
                hookInstalled: hooksInstalled
            ))
        }

        let sorted = Self.sorted(newSummaries)
        // Only publish when the UI-visible state changes. Raw CPU floats update
        // continuously and would otherwise re-render the popover every scan.
        if !Self.isUIVisibleEqual(summaries, sorted) {
            summaries = sorted
        }
        lastScan = now
    }

    private static func isUIVisibleEqual(_ lhs: [AgentSummary], _ rhs: [AgentSummary]) -> Bool {
        guard lhs.count == rhs.count else { return false }
        for (left, right) in zip(lhs, rhs) {
            if left.descriptor != right.descriptor
                || left.state != right.state
                || left.evidence != right.evidence
                || left.confidence != right.confidence
                || left.sessions != right.sessions
                || left.startedAt != right.startedAt
                || left.detail != right.detail
                || left.isEnabled != right.isEnabled
                || left.installed != right.installed
                || left.hookInstalled != right.hookInstalled {
                return false
            }
        }
        return true
    }

    private static func sorted(_ summaries: [AgentSummary]) -> [AgentSummary] {
        let order: [AgentProviderID] = [.claudeCode, .codex, .gemini, .opencode]
        return summaries.sorted { lhs, rhs in
            if lhs.state.requiresProtection != rhs.state.requiresProtection {
                return lhs.state.requiresProtection
            }
            let lhsIndex = order.firstIndex(of: lhs.descriptor.id) ?? Int.max
            let rhsIndex = order.firstIndex(of: rhs.descriptor.id) ?? Int.max
            if lhsIndex != rhsIndex { return lhsIndex < rhsIndex }
            return lhs.descriptor.displayName.localizedCaseInsensitiveCompare(rhs.descriptor.displayName) == .orderedAscending
        }
    }

    private func refreshInstallations(force: Bool) {
        guard let settings else { return }
        var installed: Set<String> = []
        var hooks: Set<String> = []
        for descriptor in ProviderRegistry.all(custom: settings.customAgents) {
            if let executable = descriptor.executableNames.first,
               AgentInstallDetector.locate(executable) != nil {
                installed.insert(descriptor.key)
            }
            if descriptor.supportsHooks, HookInstallation.isInstalled(descriptor.id) {
                hooks.insert(descriptor.key)
            }
        }
        installedKeys = installed
        hookInstalledKeys = hooks
        lastInstallRefresh = Date()
    }

    // MARK: - Hook ingestion

    private func ingestHooks(now: Date) {
        for event in eventStore.drain() {
            guard let providerID = event.providerID,
                  let state = HookEventMapping.state(for: event.event, provider: providerID) else { continue }
            if HookEventMapping.indicatesWork(event.event), settings?.isProviderEnabled(providerID) == true {
                lastWorkAt = max(lastWorkAt ?? event.timestamp, event.timestamp)
            }
            let key = "\(event.agent)|\(event.session)"
            if var existing = hookSessions[key] {
                existing.state = state
                existing.lastEvent = event.event
                existing.lastEventAt = event.timestamp
                if HookEventMapping.startsWork(event.event) { existing.startedAt = event.timestamp }
                hookSessions[key] = existing
            } else {
                hookSessions[key] = HookSession(providerID: providerID,
                                                session: event.session,
                                                state: state,
                                                lastEvent: event.event,
                                                lastEventAt: event.timestamp,
                                                startedAt: event.timestamp)
            }
        }

        // Expire old sessions (30 minutes without an event).
        hookSessions = hookSessions.filter { now.timeIntervalSince($0.value.lastEventAt) < 30 * 60 }
    }

    private func hookSignal(for provider: AgentProviderID, now: Date) -> HookSignal? {
        let sessions = hookSessions.values.filter { $0.providerID == provider }
        guard let latest = sessions.max(by: { $0.lastEventAt < $1.lastEventAt }) else { return nil }

        // With several sessions, a single running session is enough to keep the
        // Mac awake — even if another session ended most recently.
        let running = sessions.filter { $0.state == .running }
        let representative = running.max(by: { $0.lastEventAt < $1.lastEventAt }) ?? latest
        let start = running.map(\.startedAt).min() ?? representative.startedAt

        return HookSignal(state: representative.state,
                          eventName: representative.lastEvent,
                          age: now.timeIntervalSince(representative.lastEventAt),
                          startedAt: start,
                          sessionCount: max(running.count, 1))
    }

    // MARK: - Hook management

    func installHooks(for provider: AgentProviderID) throws -> String {
        var message = ""
        switch provider {
        case .claudeCode:
            try ClaudeHookInstaller.install()
            message = String(localized: "Claude Code hooks installed. New sessions report exact task boundaries.")
        case .codex:
            let installed = try CodexNotifyInstaller.install()
            message = installed
                ? String(localized: "Codex notify hook installed.")
                : String(localized: "Codex already has a notify command. Add StillOn manually — see Settings ▸ Agents.")
        case .opencode:
            try OpenCodePluginInstaller.install()
            message = String(localized: "OpenCode plugin installed. New turns report exact start and end.")
        default:
            message = String(localized: "This agent has no hook mechanism. StillOn uses process activity.")
        }
        settings?.markHookInstalled(provider, installed: true)
        refreshInstallations(force: true)
        return message
    }

    func uninstallHooks(for provider: AgentProviderID) throws {
        switch provider {
        case .claudeCode: try ClaudeHookInstaller.uninstall()
        case .codex: try CodexNotifyInstaller.uninstall()
        case .opencode: try OpenCodePluginInstaller.uninstall()
        default: break
        }
        settings?.markHookInstalled(provider, installed: false)
        refreshInstallations(force: true)
    }
}
