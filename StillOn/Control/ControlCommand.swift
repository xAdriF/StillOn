import Foundation

/// A request to the running app from the terminal (`StillOn --on 2h`) or from
/// Shortcuts. Both paths end in `StillOnControl.handle(_:)`.
enum ControlCommand: Equatable, Sendable {
    /// Turn protection on, for `minutes` if given (a timer), else until turned off.
    case on(minutes: Int?)
    case off
    case status

    var wireValue: String {
        switch self {
        case .on(let minutes): minutes.map { "on:\($0)" } ?? "on"
        case .off: "off"
        case .status: "status"
        }
    }

    init?(wireValue: String) {
        switch wireValue {
        case "on": self = .on(minutes: nil)
        case "off": self = .off
        case "status": self = .status
        default:
            guard wireValue.hasPrefix("on:"),
                  let minutes = Int(wireValue.dropFirst(3)),
                  (1...ControlCommand.maxMinutes).contains(minutes) else { return nil }
            self = .on(minutes: minutes)
        }
    }

    /// Same ceiling as the timer in the popover.
    static let maxMinutes = 1_440

    enum ParseError: Error, Equatable {
        case noCommand
        case badDuration(String)
    }

    /// Parses `--on [duration]`, `--off` or `--status` from the command line.
    static func parse(arguments: [String]) -> Result<ControlCommand, ParseError> {
        if arguments.contains("--off") { return .success(.off) }
        if arguments.contains("--status") { return .success(.status) }
        guard let index = arguments.firstIndex(of: "--on") else { return .failure(.noCommand) }
        let next = arguments.index(after: index)
        guard next < arguments.endIndex, !arguments[next].hasPrefix("-") else {
            return .success(.on(minutes: nil))
        }
        guard let minutes = parseDuration(arguments[next]) else {
            return .failure(.badDuration(arguments[next]))
        }
        return .success(.on(minutes: minutes))
    }

    /// Accepts `90`, `90m`, `2h`, `1h30m` and `1h30`. Plain numbers are minutes.
    /// Returns nil for anything else, zero, or more than 24 hours.
    static func parseDuration(_ text: String) -> Int? {
        let value = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard let match = durationPattern.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) else {
            return nil
        }
        func group(_ index: Int) -> Int? {
            Range(match.range(at: index), in: value).flatMap { Int(value[$0]) }
        }
        let hours = group(1)
        let minutes = group(2)
        guard hours != nil || minutes != nil else { return nil }
        let total = (hours ?? 0) * 60 + (minutes ?? 0)
        return (1...maxMinutes).contains(total) ? total : nil
    }

    // `2h`, `2h30`, `2h30m`, `90`, `90m`. The minutes may only drop their `m`
    // when they stand alone or follow hours.
    private static let durationPattern = try! NSRegularExpression(pattern: #"^(?:(\d{1,2})h)?(?:(\d{1,4})m?)?$"#)
}

/// The app's answer, sent back to the terminal or shown by Shortcuts.
struct ControlReply: Equatable, Sendable {
    var ok: Bool
    var isProtecting: Bool
    var message: String

    var userInfo: [String: String] {
        ["ok": ok ? "1" : "0", "protecting": isProtecting ? "1" : "0", "message": message]
    }

    init(ok: Bool, isProtecting: Bool, message: String) {
        self.ok = ok
        self.isProtecting = isProtecting
        self.message = message
    }

    init?(userInfo: [AnyHashable: Any]?) {
        guard let info = userInfo,
              let ok = info["ok"] as? String,
              let protecting = info["protecting"] as? String,
              let message = info["message"] as? String else { return nil }
        self.init(ok: ok == "1", isProtecting: protecting == "1", message: message)
    }
}

/// Names shared by the app and the command-line client.
enum ControlChannel {
    static let request = Notification.Name("com.stillon.control.request")
    static let reply = Notification.Name("com.stillon.control.reply")
    static let commandKey = "command"
    static let requestIDKey = "id"
}
