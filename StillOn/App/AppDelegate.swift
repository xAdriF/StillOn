import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appState: AppState?
    private var statusController: StatusItemController?
    private var settingsWindow: SettingsWindowController?
    private var onboardingWindow: OnboardingWindowController?
    private var isQuitting = false
    private var didShutdown = false
    private var workspaceObservers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        let state = AppState()
        appState = state
        AppAppearance.apply(state.settings.appearance)

        let settings = SettingsWindowController(app: state)
        let onboarding = OnboardingWindowController(app: state)
        settingsWindow = settings
        onboardingWindow = onboarding

        let status = StatusItemController(app: state)
        status.onOpenSettings = { tab in settings.show(tab: tab) }
        status.onQuit = { NSApp.terminate(nil) }
        statusController = status
        status.startObserving()

        registerWorkspaceObservers(for: state)
        StillOnControl.shared.attach(state)

        Task { @MainActor in
            await state.bootstrap()
            status.refreshIcon()
            status.prepare()
            if state.isShowingOnboarding, !AppInfo.isRunningTests {
                onboarding.show { [weak self] in
                    self?.statusController?.refreshIcon()
                }
            }
            #if DEBUG
            if let timer = ProcessInfo.processInfo.environment["STILLON_DEBUG_TIMER"],
               let seconds = Int(timer) {
                await state.automation.debugStartTimer(seconds: seconds)
            }
            if let rapid = ProcessInfo.processInfo.environment["STILLON_DEBUG_RAPID"],
               let count = Int(rapid) {
                let endOn = ProcessInfo.processInfo.environment["STILLON_DEBUG_RAPID_END"] == "on"
                for step in 0..<count {
                    state.setProtection(step % 2 == 0)
                }
                state.setProtection(endOn)
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                NSLog("StillOn rapid: count=%d end=%@ requested=%@ protecting=%@",
                      count, endOn ? "on" : "off",
                      state.automation.requestedProtection.map(String.init) ?? "nil",
                      state.powerManager.snapshot.isProtecting ? "yes" : "no")
            }
            if let protect = ProcessInfo.processInfo.environment["STILLON_DEBUG_PROTECT"] {
                if let delay = ProcessInfo.processInfo.environment["STILLON_DEBUG_PROTECT_DELAY"],
                   let seconds = Double(delay) {
                    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                }
                await state.setProtection(protect == "1")
                try? await Task.sleep(nanoseconds: 800_000_000)
            }
            if let quitAfter = ProcessInfo.processInfo.environment["STILLON_QUIT_AFTER"],
               let seconds = Double(quitAfter) {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                NSLog("StillOn: debug quit requested")
                self.quitCleanly()
            }
            if let demo = ProcessInfo.processInfo.environment["STILLON_UI_DEMO"] {
                switch demo {
                case "popover": status.showPopover()
                case "popover-closed":
                    status.showPopover()
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    status.closePopover()
                    try? await Task.sleep(nanoseconds: 30_000_000_000)
                    await state.shutdown()
                    exit(0)
                case "popover-cycle":
                    status.showPopover()
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    status.closePopover()
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    status.showPopover()
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    status.closePopover()
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    await state.shutdown()
                    exit(0)
                case "settings": settings.show(tab: .power)
                case "settings-agents": settings.show(tab: .agents)
                case "settings-general": settings.show(tab: .general)
                case "settings-about": settings.show(tab: .about)
                case "onboarding": onboarding.show {}
                default: break
                }

                if let captureDirectory = ProcessInfo.processInfo.environment["STILLON_CAPTURE_DIR"] {
                    let delay = Double(ProcessInfo.processInfo.environment["STILLON_CAPTURE_DELAY"] ?? "2") ?? 2
                    try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                    let url = URL(fileURLWithPath: captureDirectory)
                        .appendingPathComponent("live-\(demo).png")
                    switch demo {
                    case "popover": status.capturePopover(to: url)
                    case "settings", "settings-agents", "settings-general", "settings-about":
                        settings.capture(to: url)
                    case "onboarding": onboarding.capture(to: url)
                    default: break
                    }
                    await state.shutdown()
                    exit(0)
                }
            }
            if DebugSnapshot.isEnabled {
                DebugSnapshot.export(app: state)
                await state.shutdown()
                exit(0)
            }
            #endif
        }
    }

    private func registerWorkspaceObservers(for state: AppState) {
        let center = NSWorkspace.shared.notificationCenter
        let wake = center.addObserver(forName: NSWorkspace.didWakeNotification,
                                      object: nil, queue: .main) { [weak state] _ in
            Task { @MainActor in await state?.handleWake() }
        }
        let sessionActive = center.addObserver(forName: NSWorkspace.sessionDidBecomeActiveNotification,
                                               object: nil, queue: .main) { [weak state] _ in
            Task { @MainActor in await state?.handleWake() }
        }
        workspaceObservers = [wake, sessionActive]
    }

    /// Normal quit path: release every mechanism while the run loop is healthy,
    /// then terminate. `NSApplication`'s `.terminateLater` reply is not reliably
    /// scheduled once the termination loop starts, so cleanup happens first.
    func quitCleanly() {
        guard !isQuitting else { return }
        isQuitting = true
        Task { @MainActor in
            NSLog("StillOn: shutdown start")
            await appState?.shutdown()
            didShutdown = true
            NSLog("StillOn: shutdown complete, terminating")
            NSApp.terminate(nil)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !didShutdown else { return .terminateNow }

        // Unexpected termination (logout, system shutdown, SIGTERM through
        // AppKit): release the unprivileged assertion synchronously. If the
        // closed-lid setting is still engaged, the helper's 90-second lease
        // restores it, and the next launch repairs the journal.
        NSLog("StillOn: terminating without clean shutdown; releasing assertion")
        appState?.prepareForForcedTermination()
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        statusController?.stopObserving()
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers.forEach { center.removeObserver($0) }
        workspaceObservers.removeAll()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
