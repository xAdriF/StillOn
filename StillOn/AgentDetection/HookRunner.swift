import Foundation
import Observation

/// CLI-side hook entry point.
///
/// Invoked as `StillOn --hook <agent> <event>` by Claude Code or Codex. Reads
/// the payload from stdin only to extract `session_id`, then writes a minimal
/// event file and exits immediately (always with status 0 so the agent is never
/// blocked). Prompt text, transcripts and tool payloads are never stored.
enum HookRunner {
    static var isHookInvocation: Bool {
        CommandLine.arguments.contains("--hook")
    }

    static func run() -> Int32 {
        let arguments = CommandLine.arguments
        guard let flagIndex = arguments.firstIndex(of: "--hook"),
              arguments.count > flagIndex + 2 else { return 0 }

        let agent = arguments[flagIndex + 1]
        let event = arguments[flagIndex + 2]

        // Drain stdin completely (bounded) so the agent's write never blocks.
        var input = Data()
        let limit = 1_000_000
        while input.count < limit {
            let chunk = FileHandle.standardInput.availableData
            if chunk.isEmpty { break }
            input.append(chunk)
        }

        var session = "process-\(getppid())"
        if let object = try? JSONSerialization.jsonObject(with: input) as? [String: Any] {
            if let identifier = object["session_id"] as? String, !identifier.isEmpty {
                session = String(identifier.prefix(64))
            } else if let identifier = object["sessionId"] as? String, !identifier.isEmpty {
                session = String(identifier.prefix(64))
            }
        }

        // Defensive: keep only identifier-safe characters.
        session = session.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        if session.isEmpty { session = "unknown" }

        let payload = HookEvent(agent: agent, event: event, session: session, timestamp: Date())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(payload) else { return 0 }

        AppInfo.prepareDirectories()
        let filename = "\(agent)-\(session)-\(Int(Date().timeIntervalSince1970 * 1000))-\(getpid()).json"
        let url = AppInfo.agentEventsDirectory.appendingPathComponent(filename)
        try? data.write(to: url, options: .atomic)
        return 0
    }
}
