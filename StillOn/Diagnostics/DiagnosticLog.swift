import Foundation
import Observation
import os

/// Local-only diagnostics. Every message is a fixed-format string; no command
/// output, file paths from user projects, prompts or conversation content is
/// ever recorded.
enum Log {
    private static let subsystem = "com.stillon.StillOn"

    static let power = Logger(subsystem: subsystem, category: "power")
    static let agents = Logger(subsystem: subsystem, category: "agents")
    static let helper = Logger(subsystem: subsystem, category: "helper")
    static let automation = Logger(subsystem: subsystem, category: "automation")
    static let hooks = Logger(subsystem: subsystem, category: "hooks")
    static let ui = Logger(subsystem: subsystem, category: "ui")
}

/// A small in-memory event log surfaced in Settings ▸ About ▸ Diagnostics.
/// Bounded so it can never grow with uptime.
@MainActor
@Observable
final class DiagnosticLog {
    struct Entry: Identifiable, Equatable {
        let id = UUID()
        let date: Date
        let level: Level
        let category: String
        let message: String

        enum Level: String {
            case info = "Info"
            case warning = "Warning"
            case error = "Error"
        }
    }

    private(set) var entries: [Entry] = []
    private let limit = 200

    func record(_ level: Entry.Level, _ category: String, _ message: String) {
        entries.append(Entry(date: Date(), level: level, category: category, message: message))
        if entries.count > limit {
            entries.removeFirst(entries.count - limit)
        }
        switch level {
        case .info: Log.agents.debug("\(category, privacy: .public): \(message, privacy: .public)")
        case .warning: Log.agents.warning("\(category, privacy: .public): \(message, privacy: .public)")
        case .error: Log.agents.error("\(category, privacy: .public): \(message, privacy: .public)")
        }
    }

    func info(_ category: String, _ message: String) { record(.info, category, message) }
    func warning(_ category: String, _ message: String) { record(.warning, category, message) }
    func error(_ category: String, _ message: String) { record(.error, category, message) }

    /// Plain-text export for the Diagnostics pane / bug reports.
    func exportText() -> String {
        let formatter = ISO8601DateFormatter()
        var lines = ["StillOn \(AppInfo.versionDisplay) — diagnostics",
                     "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
                     "Generated \(formatter.string(from: Date()))",
                     ""]
        for entry in entries {
            lines.append("\(formatter.string(from: entry.date))  \(entry.level.rawValue.uppercased())  [\(entry.category)] \(entry.message)")
        }
        return lines.joined(separator: "\n")
    }
}
