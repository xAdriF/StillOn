import Foundation

/// One event written by an agent hook. Deliberately contains no prompt text, no
/// transcript path, no tool input and no project path.
struct HookEvent: Codable, Sendable, Equatable {
    var agent: String
    var event: String
    var session: String
    var timestamp: Date

    var providerID: AgentProviderID? { AgentProviderID(key: agent) }
}

/// Reads (and consumes) the small JSON spool files written by `StillOn --hook`.
struct HookEventStore {
    let directory: URL

    init(directory: URL = AppInfo.agentEventsDirectory) {
        self.directory = directory
    }

    func drain() -> [HookEvent] {
        let manager = FileManager.default
        guard let urls = try? manager.contentsOfDirectory(at: directory,
                                                          includingPropertiesForKeys: [.contentModificationDateKey],
                                                          options: [.skipsHiddenFiles]) else { return [] }

        var events: [HookEvent] = []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let now = Date()

        for url in urls where url.pathExtension == "json" {
            defer { try? manager.removeItem(at: url) }
            guard let data = try? Data(contentsOf: url) else { continue }
            guard let event = try? decoder.decode(HookEvent.self, from: data) else { continue }
            // Discard anything ancient that a crashed hook might have left behind.
            if now.timeIntervalSince(event.timestamp) < 6 * 3600 {
                events.append(event)
            }
        }
        return events.sorted { $0.timestamp < $1.timestamp }
    }

    /// Removes stale files without parsing them (called at startup).
    func purgeOlderThan(_ interval: TimeInterval) {
        let manager = FileManager.default
        guard let urls = try? manager.contentsOfDirectory(at: directory,
                                                          includingPropertiesForKeys: [.contentModificationDateKey],
                                                          options: [.skipsHiddenFiles]) else { return }
        let cutoff = Date().addingTimeInterval(-interval)
        for url in urls {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
            if let date = values?.contentModificationDate, date < cutoff {
                try? manager.removeItem(at: url)
            }
        }
    }
}

/// Maps a hook event name to an agent state, per provider.
enum HookEventMapping {
    static func state(for event: String, provider: AgentProviderID) -> AgentState? {
        switch provider {
        case .claudeCode:
            switch event {
            case "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PreCompact":
                return .running
            case "Notification":
                // Claude Code notifies for permission requests and idle prompts.
                return .waitingForInput
            case "Stop", "SubagentStop":
                return .waitingForInput
            case "SessionEnd":
                return .finished
            default:
                return nil
            }
        case .codex:
            switch event {
            case "agent-turn-complete":
                return .waitingForInput
            default:
                return nil
            }
        case .opencode:
            switch event {
            case "SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse":
                return .running
            case "Notification":
                return .waitingForInput
            case "Stop":
                return .waitingForInput
            case "SessionEnd":
                return .finished
            default:
                return nil
            }
        default:
            return nil
        }
    }

    /// Events that prove an agent did some work. Opening or closing a session,
    /// or an idle reminder, proves nothing.
    static func indicatesWork(_ event: String) -> Bool {
        !["SessionStart", "SessionEnd", "Notification"].contains(event)
    }

    /// Events that mark the beginning of a unit of work (used for durations).
    static func startsWork(_ event: String) -> Bool {
        ["SessionStart", "UserPromptSubmit"].contains(event)
    }
}
