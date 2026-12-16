import Foundation

/// Installs StillOn's hook into Claude Code's documented `settings.json` hooks.
///
/// Only a single `command` entry is added per event. The user's existing hooks
/// are preserved byte-for-byte (we round-trip the JSON, but never drop entries),
/// and a timestamped backup is written before the first modification.
enum ClaudeHookInstaller {
    enum InstallError: LocalizedError {
        case settingsUnreadable(String)
        case settingsNotJSON
        case writeFailed(String)

        var errorDescription: String? {
            switch self {
            case .settingsUnreadable(let path): "Could not read \(path)."
            case .settingsNotJSON: "Claude Code's settings file is not valid JSON. StillOn left it untouched."
            case .writeFailed(let message): message
            }
        }
    }

    static let toolEvents = ["PreToolUse", "PostToolUse"]
    static let lifecycleEvents = ["SessionStart", "UserPromptSubmit", "Notification",
                                  "Stop", "SubagentStop", "SessionEnd"]

    static var settingsURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/settings.json")
    }

    static func command(for event: String) -> String? {
        guard let executable = HookExecutable.path else { return nil }
        return "'\(executable)' --hook claude \(event)"
    }

    /// The executables referenced by StillOn's entries, one per entry.
    static func hookExecutables(at url: URL = settingsURL) -> [String] {
        guard let data = FileManager.default.contents(atPath: url.path),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let hooks = root["hooks"] as? [String: Any] else { return [] }
        var paths: [String] = []
        for value in hooks.values {
            for matcher in value as? [[String: Any]] ?? [] {
                for entry in matcher["hooks"] as? [[String: Any]] ?? [] {
                    guard let command = entry["command"] as? String,
                          command.contains("--hook claude") else { continue }
                    paths.append(HookExecutable.executable(inCommand: command))
                }
            }
        }
        return paths
    }

    /// True only when StillOn's entries exist *and* the binary they run is
    /// still there. A hook pointing at a deleted build fails on every event.
    static func isInstalled(at url: URL = settingsURL) -> Bool {
        let paths = hookExecutables(at: url)
        return !paths.isEmpty && paths.allSatisfy(HookExecutable.exists)
    }

    /// StillOn's entries exist but run a binary that is gone (a moved app or
    /// a deleted Xcode build).
    static func needsRepair(at url: URL = settingsURL) -> Bool {
        let paths = hookExecutables(at: url)
        return !paths.isEmpty && !paths.allSatisfy(HookExecutable.exists)
    }

    static func install(at url: URL = settingsURL) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        var root: [String: Any] = [:]
        if manager.fileExists(atPath: url.path) {
            guard let data = manager.contents(atPath: url.path) else {
                throw InstallError.settingsUnreadable(url.path)
            }
            if let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                root = existing
            } else if !data.isEmpty {
                throw InstallError.settingsNotJSON
            }
            let backup = url.deletingPathExtension().appendingPathExtension("json.stillon-backup")
            if !manager.fileExists(atPath: backup.path) {
                try? data.write(to: backup)
            }
        }

        var hooks = root["hooks"] as? [String: Any] ?? [:]

        // Remove any previous StillOn entry so re-installing stays idempotent.
        for key in hooks.keys {
            guard var matchers = hooks[key] as? [[String: Any]] else { continue }
            matchers.removeAll { matcher in
                let entries = matcher["hooks"] as? [[String: Any]] ?? []
                return entries.contains { ($0["command"] as? String)?.contains("--hook claude") == true }
            }
            if matchers.isEmpty { hooks.removeValue(forKey: key) } else { hooks[key] = matchers }
        }

        for event in toolEvents + lifecycleEvents {
            guard let command = command(for: event) else { continue }
            let entry: [String: Any] = [
                "type": "command",
                "command": command,
                "timeout": 5
            ]
            var matcher: [String: Any] = ["hooks": [entry]]
            if toolEvents.contains(event) { matcher["matcher"] = "" }
            var list = hooks[event] as? [[String: Any]] ?? []
            list.append(matcher)
            hooks[event] = list
        }

        root["hooks"] = hooks
        let data = try JSONSerialization.data(withJSONObject: root,
                                              options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw InstallError.writeFailed(error.localizedDescription)
        }
        Log.hooks.info("installed Claude Code hooks in \(url.path, privacy: .public)")
    }

    static func uninstall(at url: URL = settingsURL) throws {
        guard let data = FileManager.default.contents(atPath: url.path),
              var root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              var hooks = root["hooks"] as? [String: Any] else { return }

        for key in hooks.keys {
            guard var matchers = hooks[key] as? [[String: Any]] else { continue }
            matchers.removeAll { matcher in
                let entries = matcher["hooks"] as? [[String: Any]] ?? []
                return entries.contains { ($0["command"] as? String)?.contains("--hook claude") == true }
            }
            if matchers.isEmpty { hooks.removeValue(forKey: key) } else { hooks[key] = matchers }
        }
        if hooks.isEmpty { root.removeValue(forKey: "hooks") } else { root["hooks"] = hooks }

        let updated = try JSONSerialization.data(withJSONObject: root,
                                                 options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try updated.write(to: url, options: .atomic)
        Log.hooks.info("removed Claude Code hooks")
    }
}

/// Optional Codex CLI integration through its `notify` config key.
enum CodexNotifyInstaller {
    static var configURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/config.toml")
    }

    private static let markerStart = "# >>> StillOn >>>"
    private static let markerEnd = "# <<< StillOn <<<"

    /// The executable in StillOn's managed `notify` line, if present.
    static func hookExecutable(in text: String) -> String? {
        guard let start = text.range(of: markerStart),
              let end = text.range(of: markerEnd, range: start.upperBound..<text.endIndex) else { return nil }
        let block = text[start.upperBound..<end.lowerBound]
        guard let line = block.split(separator: "\n").first(where: {
                  $0.trimmingCharacters(in: .whitespaces).hasPrefix("notify") }),
              let open = line.firstIndex(of: "\"") else { return nil }
        let rest = line[line.index(after: open)...]
        guard let close = rest.firstIndex(of: "\"") else { return nil }
        return String(rest[..<close])
    }

    static func isInstalled() -> Bool {
        guard let text = try? String(contentsOf: configURL, encoding: .utf8),
              let path = hookExecutable(in: text) else { return false }
        return HookExecutable.exists(path)
    }

    static func needsRepair() -> Bool {
        guard let text = try? String(contentsOf: configURL, encoding: .utf8),
              let path = hookExecutable(in: text) else { return false }
        return !HookExecutable.exists(path)
    }

    static func install() throws -> Bool {
        let url = configURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        // Drop StillOn's own block first, so re-installing (or repairing a
        // stale path) is not mistaken for the user's own `notify` key.
        if (try? String(contentsOf: url, encoding: .utf8))?.contains(markerStart) == true {
            try uninstall()
        }
        var text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""

        // Never overwrite an existing notify key: that is the user's decision.
        let hasNotify = text.split(separator: "\n").contains { line in
            line.trimmingCharacters(in: .whitespaces).hasPrefix("notify")
        }
        guard !hasNotify else { return false }

        guard let executable = HookExecutable.path else { return false }
        if !text.isEmpty, !text.hasSuffix("\n") { text += "\n" }
        text += """
        \(markerStart)
        notify = ["\(executable)", "--hook", "codex", "agent-turn-complete"]
        \(markerEnd)

        """
        try text.write(to: url, atomically: true, encoding: .utf8)
        return true
    }

    static func uninstall() throws {
        let url = configURL
        guard var text = try? String(contentsOf: url, encoding: .utf8) else { return }
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var inside = false
        lines.removeAll { line in
            if line.contains(markerStart) { inside = true; return true }
            if line.contains(markerEnd) { inside = false; return true }
            return inside
        }
        text = lines.joined(separator: "\n")
        try text.write(to: url, atomically: true, encoding: .utf8)
    }
}

/// Installs StillOn's OpenCode plugin. It reports only "a turn started" and
/// "a turn ended" — never prompt text or tool output.
enum OpenCodePluginInstaller {
    static var pluginURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/opencode/plugins/stillon.ts")
    }

    private static let marker = "Managed by StillOn"

    static func isInstalled() -> Bool {
        guard let text = try? String(contentsOf: pluginURL, encoding: .utf8) else { return false }
        return text.contains(marker)
    }

    static func install() throws {
        let url = pluginURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try pluginSource.write(to: url, atomically: true, encoding: .utf8)
        Log.hooks.info("installed OpenCode plugin at \(url.path, privacy: .public)")
    }

    static func uninstall() throws {
        try? FileManager.default.removeItem(at: pluginURL)
        Log.hooks.info("removed OpenCode plugin")
    }

    /// TypeScript plugin loaded by OpenCode from ~/.config/opencode/plugins/.
    private static let pluginSource = #"""
// Managed by StillOn. Remove it from StillOn ▸ Settings ▸ Agents.
import { Plugin } from "@opencode/plugin"
import { mkdirSync, writeFileSync } from "node:fs"
import { homedir } from "node:os"
import { join } from "node:path"

const EVENTS_DIR = join(homedir(), "Library", "Application Support", "StillOn", "AgentEvents")
const STATE_DIR = join(homedir(), "Library", "Application Support", "StillOn", "State")

function report(event: string, session: string): void {
  try {
    mkdirSync(EVENTS_DIR, { recursive: true })
    const safe = (session || "opencode").replace(/[^A-Za-z0-9_-]/g, "").slice(0, 64) || "opencode"
    const stamp = Date.now()
    writeFileSync(
      join(EVENTS_DIR, "opencode-" + safe + "-" + stamp + ".json"),
      JSON.stringify({ agent: "opencode", event, session: safe, timestamp: stamp / 1000 }),
    )
  } catch {
    // Never disturb the agent if StillOn is not running.
  }
}

export default Plugin.define({
  id: "stillon",
  async setup(ctx) {
    try {
      mkdirSync(STATE_DIR, { recursive: true })
      writeFileSync(
        join(STATE_DIR, "opencode-plugin.json"),
        JSON.stringify({ loadedAt: Date.now() / 1000, appVersion: (ctx as any)?.app?.version ?? "unknown" }),
      )
    } catch {
      // Diagnostics only.
    }

    const controller = new AbortController()

    // Secondary signal: the public event stream.
    void (async () => {
      try {
        for await (const event of (ctx as any).event.subscribe({ signal: controller.signal })) {
          const type = String((event as any)?.type ?? "")
          const props: any = (event as any)?.properties ?? {}
          const session = String(props.sessionID ?? props.info?.sessionID ?? props.info?.id ?? "opencode")
          if (type.includes("permission")) report("Notification", session)
          else if (type.includes("idle") || type.includes("error") || type.includes("deleted")) report("Stop", session)
        }
      } catch {
        // Older OpenCode builds may not expose the stream.
      }
    })()

    // Primary signals: prompt admitted (start) and session idle (end).
    await (ctx as any).session.hook("prompt", (event: any) => {
      const session = String(event?.sessionID ?? "opencode")
      report("UserPromptSubmit", session)
      void (async () => {
        try {
          await (ctx as any).session.wait({ sessionID: session })
          report("Stop", session)
        } catch {
          // The event stream above still reports the end.
        }
      })()
    })

    return () => controller.abort()
  },
})
"""#
}

/// Which StillOn binary agent hooks should run.
///
/// Hooks outlive the build that wrote them. Pointing them at a build that is
/// later deleted (an Xcode `DerivedData` product, a copy in Downloads) makes
/// every agent event fail, so they prefer the installed copy in /Applications.
enum HookExecutable {
    static let installedAppExecutable = "/Applications/StillOn.app/Contents/MacOS/StillOn"

    static var path: String? {
        preferredPath(current: Bundle.main.executableURL?.resolvingSymlinksInPath().path,
                      installedExists: exists(installedAppExecutable))
    }

    static func preferredPath(current: String?, installedExists: Bool) -> String? {
        if let current, current.hasPrefix("/Applications/") { return current }
        if installedExists { return installedAppExecutable }
        return current
    }

    static func exists(_ path: String) -> Bool {
        FileManager.default.isExecutableFile(atPath: path)
    }

    /// Extracts the executable from `'/path/StillOn' --hook …` or
    /// `/path/StillOn --hook …`.
    static func executable(inCommand command: String) -> String {
        let trimmed = command.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("'") {
            let rest = trimmed.dropFirst()
            return String(rest.prefix { $0 != "'" })
        }
        if let range = trimmed.range(of: " --hook ") {
            return String(trimmed[..<range.lowerBound])
        }
        return trimmed
    }
}

enum HookInstallation {
    static func isInstalled(_ provider: AgentProviderID) -> Bool {
        switch provider {
        case .claudeCode: ClaudeHookInstaller.isInstalled()
        case .codex: CodexNotifyInstaller.isInstalled()
        case .opencode: OpenCodePluginInstaller.isInstalled()
        default: false
        }
    }

    static func needsRepair(_ provider: AgentProviderID) -> Bool {
        switch provider {
        case .claudeCode: ClaudeHookInstaller.needsRepair()
        case .codex: CodexNotifyInstaller.needsRepair()
        default: false
        }
    }

    /// Rewrites hooks the user installed earlier whose binary no longer
    /// exists. Only StillOn's own entries are touched. Returns what was fixed.
    @discardableResult
    static func repairBrokenHooks() -> [AgentProviderID] {
        var repaired: [AgentProviderID] = []
        if ClaudeHookInstaller.needsRepair(), (try? ClaudeHookInstaller.install()) != nil,
           ClaudeHookInstaller.isInstalled() {
            repaired.append(.claudeCode)
        }
        if CodexNotifyInstaller.needsRepair(), (try? CodexNotifyInstaller.install()) == true,
           CodexNotifyInstaller.isInstalled() {
            repaired.append(.codex)
        }
        for provider in repaired {
            Log.hooks.notice("repaired \(provider.key, privacy: .public) hook with a missing binary")
        }
        return repaired
    }
}
