import AppKit

/// `StillOn --on [duration]`, `StillOn --off` and `StillOn --status`.
///
/// Sends the request to the running app (launching it in the background if it
/// is not running) and prints its answer. Exit status: 0 when protection is on
/// afterwards, 1 when it is off, 2 on an error.
enum CLIControl {
    static func isControlInvocation(_ arguments: [String]) -> Bool {
        arguments.contains("--on") || arguments.contains("--off") || arguments.contains("--status")
    }

    static let usage = """
    Usage: StillOn --on [duration]   keep this Mac awake (until --off, or for 90m, 2h, 1h30m)
           StillOn --off             restore normal sleep
           StillOn --status          show whether protection is on
    Exit status: 0 on, 1 off, 2 error.
    """

    @MainActor
    static func run(arguments: [String]) -> Int32 {
        let command: ControlCommand
        switch ControlCommand.parse(arguments: arguments) {
        case .success(let parsed):
            command = parsed
        case .failure(.badDuration(let text)):
            printError(String(localized: "Invalid duration “\(text)”. Use minutes (90, 90m), hours (2h) or both (1h30m), up to 24 h."))
            printError(usage)
            return 2
        case .failure(.noCommand):
            printError(usage)
            return 2
        }

        if !isAppRunning {
            if command == .status {
                print(String(localized: "Off. StillOn is not running."))
                return 1
            }
            guard launchApp() else {
                printError(String(localized: "Could not launch StillOn."))
                return 2
            }
        }

        guard let reply = send(command, timeout: 30) else {
            printError(String(localized: "StillOn did not answer. Is it running, and is this the same copy of the app?"))
            return 2
        }
        if reply.ok {
            print(reply.message)
        } else {
            printError(reply.message)
            if command != .status, command != .off { return 2 }
        }
        return reply.isProtecting ? 0 : 1
    }

    // MARK: - Transport

    private static var isAppRunning: Bool {
        let me = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: AppInfo.bundleIdentifier)
            .contains { $0.processIdentifier != me && !$0.isTerminated }
    }

    /// Opens this copy of the app without bringing anything to the front.
    @MainActor
    private static func launchApp() -> Bool {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        var launched = false
        var finished = false
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { app, _ in
            launched = app != nil
            finished = true
        }
        let deadline = Date().addingTimeInterval(15)
        while !finished, Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return launched
    }

    /// Posts the request until the app answers it. Repeating covers an app that
    /// is still starting and has not begun listening yet; the app ignores
    /// copies of a request it already handled.
    private static func send(_ command: ControlCommand, timeout: TimeInterval) -> ControlReply? {
        let id = UUID().uuidString
        let center = DistributedNotificationCenter.default()
        var reply: ControlReply?
        let observer = center.addObserver(forName: ControlChannel.reply, object: id, queue: nil) { notification in
            reply = ControlReply(userInfo: notification.userInfo)
        }
        defer { center.removeObserver(observer) }

        let deadline = Date().addingTimeInterval(timeout)
        var nextPost = Date.distantPast
        var posts = 0
        while reply == nil, Date() < deadline {
            // Re-post while the app may still be starting; after a few tries it
            // is clearly listening and busy applying the change.
            if Date() >= nextPost, posts < 10 {
                center.postNotificationName(ControlChannel.request, object: id,
                                            userInfo: [ControlChannel.commandKey: command.wireValue],
                                            deliverImmediately: true)
                posts += 1
                nextPost = Date().addingTimeInterval(1)
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return reply
    }

    private static func printError(_ text: String) {
        FileHandle.standardError.write(Data((text + "\n").utf8))
    }
}
