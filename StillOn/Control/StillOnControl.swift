import Foundation

/// Carries out terminal and Shortcuts requests inside the running app, with the
/// same safety checks as the switch in the popover.
///
/// The terminal reaches it through a distributed notification. Any process of
/// this user can post one, exactly as any of them could run `pmset` or click
/// the menu bar item: it only gets on, off and status, never a password
/// prompt it did not already have consent for.
@MainActor
final class StillOnControl: NSObject {
    static let shared = StillOnControl()

    private weak var app: AppState?
    private var isListening = false
    /// Requests already answered. The client re-posts until it hears back, so
    /// the same request can arrive more than once.
    private var handledRequests: [String] = []

    func attach(_ app: AppState) {
        self.app = app
        guard !isListening else { return }
        isListening = true
        // A menu bar app is never the active app, so ask for immediate delivery
        // instead of the default queueing for inactive apps.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(didReceiveRequest(_:)),
            name: ControlChannel.request, object: nil,
            suspensionBehavior: .deliverImmediately)
    }

    @objc private func didReceiveRequest(_ notification: Notification) {
        let id = notification.object as? String
        let info = notification.userInfo
        Task { @MainActor in await self.receive(id: id, info: info) }
    }

    private func receive(id: String?, info: [AnyHashable: Any]?) async {
        guard let id, !handledRequests.contains(id),
              let wire = info?[ControlChannel.commandKey] as? String else { return }
        handledRequests.append(id)
        if handledRequests.count > 32 { handledRequests.removeFirst() }

        let reply: ControlReply
        if let command = ControlCommand(wireValue: wire) {
            reply = await handle(command)
        } else {
            reply = ControlReply(ok: false, isProtecting: app?.powerManager.snapshot.isProtecting ?? false,
                                 message: "Unknown command")
        }
        DistributedNotificationCenter.default().postNotificationName(
            ControlChannel.reply, object: id, userInfo: reply.userInfo, deliverImmediately: true)
    }

    /// Runs one command and reports the resulting state.
    func handle(_ command: ControlCommand) async -> ControlReply {
        guard let app = await readyApp() else {
            return ControlReply(ok: false, isProtecting: false,
                                message: String(localized: "StillOn is still starting. Try again in a moment."))
        }

        switch command {
        case .status:
            return statusReply(app)
        case .off:
            app.setProtection(false)
            await waitForRequests(app)
            return statusReply(app)
        case .on(let minutes):
            if let minutes {
                await app.automation.startTimer(minutes: minutes, remember: false)
            } else {
                app.setProtection(true)
            }
            await waitForRequests(app)
            if let blocked = app.automation.protectionBlockedReason {
                return ControlReply(ok: false, isProtecting: false, message: blocked)
            }
            var reply = statusReply(app)
            reply.ok = app.powerManager.snapshot.isProtecting
            return reply
        }
    }

    /// When launched by Shortcuts or the terminal, the app may still be
    /// starting up; wait for it rather than acting on half-built state.
    private func readyApp() async -> AppState? {
        for _ in 0..<100 {
            if let app, app.isBootstrapped { return app }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return nil
    }

    /// Protection requests are queued; wait until the last one has applied.
    private func waitForRequests(_ app: AppState) async {
        // Let the queued request start before checking that it finished.
        try? await Task.sleep(nanoseconds: 50_000_000)
        for _ in 0..<300 where app.automation.requestedProtection != nil {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    private func statusReply(_ app: AppState) -> ControlReply {
        let snapshot = app.powerManager.snapshot
        guard snapshot.isProtecting else {
            return ControlReply(ok: true, isProtecting: false,
                                message: String(localized: "Off. This Mac sleeps normally."))
        }
        var parts = [snapshot.levels.contains(.preventLidSleep)
                     ? String(localized: "On. This Mac stays awake, even with the lid closed.")
                     : String(localized: "On. Idle sleep is blocked; closing the lid will still sleep this Mac.")]
        if let deadline = app.automation.timerDeadline {
            let time = deadline.formatted(date: .omitted, time: .shortened)
            parts.append(String(localized: "Timer ends at \(time)."))
        }
        if let note = app.protectionNote, app.automation.isWatchingAgents {
            parts.append(note)
        }
        return ControlReply(ok: true, isProtecting: true, message: parts.joined(separator: " "))
    }
}
