import XCTest
@testable import StillOn

final class HookIntegrationTests: XCTestCase {
    func testClaudeEventMapping() {
        XCTAssertEqual(HookEventMapping.state(for: "PreToolUse", provider: .claudeCode), .running)
        XCTAssertEqual(HookEventMapping.state(for: "UserPromptSubmit", provider: .claudeCode), .running)
        XCTAssertEqual(HookEventMapping.state(for: "Notification", provider: .claudeCode), .waitingForInput)
        XCTAssertEqual(HookEventMapping.state(for: "Stop", provider: .claudeCode), .waitingForInput)
        XCTAssertEqual(HookEventMapping.state(for: "SessionEnd", provider: .claudeCode), .finished)
        XCTAssertNil(HookEventMapping.state(for: "SomethingElse", provider: .claudeCode))
    }

    func testCodexEventMapping() {
        XCTAssertEqual(HookEventMapping.state(for: "agent-turn-complete", provider: .codex), .waitingForInput)
    }

    func testUnknownProviderHasNoMapping() {
        XCTAssertNil(HookEventMapping.state(for: "PreToolUse", provider: .gemini))
    }

    func testHookEventFileDrain() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stillon-hook-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = HookEventStore(directory: directory)
        let event = HookEvent(agent: "claude", event: "PreToolUse",
                              session: "abc", timestamp: Date())
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        try encoder.encode(event).write(to: directory.appendingPathComponent("one.json"))
        try encoder.encode(HookEvent(agent: "claude", event: "Stop", session: "abc",
                                     timestamp: Date().addingTimeInterval(1)))
            .write(to: directory.appendingPathComponent("two.json"))
        try Data("not json".utf8).write(to: directory.appendingPathComponent("bad.json"))

        let drained = store.drain()
        XCTAssertEqual(drained.count, 2)
        XCTAssertEqual(drained.first?.event, "PreToolUse")
        XCTAssertEqual(drained.last?.event, "Stop")

        // Files are consumed so nothing accumulates.
        XCTAssertTrue((try? FileManager.default.contentsOfDirectory(atPath: directory.path))?.isEmpty ?? false)
    }

    func testStaleEventsAreDiscarded() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stillon-hook-stale-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let old = HookEvent(agent: "claude", event: "PreToolUse", session: "old",
                            timestamp: Date().addingTimeInterval(-7 * 3600))
        try encoder.encode(old).write(to: directory.appendingPathComponent("old.json"))

        XCTAssertTrue(HookEventStore(directory: directory).drain().isEmpty)
    }

    // MARK: - Claude settings.json merge

    private func makeTempSettings(_ json: String?) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stillon-settings-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("settings.json")
        if let json {
            try Data(json.utf8).write(to: url)
        }
        return url
    }

    func testInstallAddsHooksAndPreservesExistingConfiguration() throws {
        let url = try makeTempSettings("""
        {
          "model": "opus",
          "hooks": {
            "PreToolUse": [
              { "matcher": "Bash", "hooks": [ { "type": "command", "command": "echo existing" } ] }
            ]
          }
        }
        """)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try ClaudeHookInstaller.install(at: url)
        XCTAssertTrue(ClaudeHookInstaller.isInstalled(at: url))

        let data = try Data(contentsOf: url)
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(root["model"] as? String, "opus")
        let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
        let preTool = try XCTUnwrap(hooks["PreToolUse"] as? [[String: Any]])
        let commands = preTool.compactMap { matcher -> String? in
            let entries = matcher["hooks"] as? [[String: Any]]
            return entries?.first?["command"] as? String
        }
        XCTAssertTrue(commands.contains("echo existing"), "user hooks must be preserved")
        XCTAssertTrue(commands.contains { $0.contains("--hook claude") }, "StillOn hook must be added")
        XCTAssertNotNil(hooks["Stop"])
        XCTAssertNotNil(hooks["SessionEnd"])
    }

    func testInstallIsIdempotent() throws {
        let url = try makeTempSettings(nil)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try ClaudeHookInstaller.install(at: url)
        try ClaudeHookInstaller.install(at: url)
        let data = try Data(contentsOf: url)
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
        let preTool = try XCTUnwrap(hooks["PreToolUse"] as? [[String: Any]])
        XCTAssertEqual(preTool.count, 1, "re-installing must not duplicate entries")
    }

    func testUninstallRemovesOnlyStillOnHooks() throws {
        let url = try makeTempSettings("""
        {
          "hooks": {
            "Stop": [
              { "hooks": [ { "type": "command", "command": "say done" } ] }
            ]
          }
        }
        """)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        try ClaudeHookInstaller.install(at: url)
        try ClaudeHookInstaller.uninstall(at: url)
        XCTAssertFalse(ClaudeHookInstaller.isInstalled(at: url))

        let data = try Data(contentsOf: url)
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let hooks = try XCTUnwrap(root["hooks"] as? [String: Any])
        let stop = try XCTUnwrap(hooks["Stop"] as? [[String: Any]])
        let command = (stop.first?["hooks"] as? [[String: Any]])?.first?["command"] as? String
        XCTAssertEqual(command, "say done")
    }

    func testInvalidJSONIsLeftUntouched() throws {
        let invalid = "{ this is not json"
        let url = try makeTempSettings(invalid)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        XCTAssertThrowsError(try ClaudeHookInstaller.install(at: url))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), invalid)
    }

    func testHookPointingAtMissingBinaryIsBroken() throws {
        let url = try makeTempSettings("""
        {
          "hooks": {
            "Stop": [
              { "hooks": [ { "type": "command",
                "command": "'/nonexistent/DerivedData/StillOn.app/Contents/MacOS/StillOn' --hook claude Stop" } ] }
            ]
          }
        }
        """)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

        XCTAssertFalse(ClaudeHookInstaller.isInstalled(at: url))
        XCTAssertTrue(ClaudeHookInstaller.needsRepair(at: url))

        // Re-installing replaces the stale entry with a binary that exists.
        try ClaudeHookInstaller.install(at: url)
        XCTAssertTrue(ClaudeHookInstaller.isInstalled(at: url))
        XCTAssertFalse(ClaudeHookInstaller.needsRepair(at: url))
        XCTAssertFalse(ClaudeHookInstaller.hookExecutables(at: url).contains { $0.hasPrefix("/nonexistent") })
    }

    func testHookExecutableParsing() {
        XCTAssertEqual(HookExecutable.executable(inCommand: "'/A B/StillOn' --hook claude Stop"), "/A B/StillOn")
        XCTAssertEqual(HookExecutable.executable(inCommand: "/x/StillOn --hook claude Stop"), "/x/StillOn")
        let codex = """
        model = "o3"
        # >>> StillOn >>>
        notify = ["/gone/StillOn", "--hook", "codex", "agent-turn-complete"]
        # <<< StillOn <<<
        """
        XCTAssertEqual(CodexNotifyInstaller.hookExecutable(in: codex), "/gone/StillOn")
        XCTAssertNil(CodexNotifyInstaller.hookExecutable(in: "notify = [\"/other\"]"))
    }

    func testHooksPreferTheInstalledApp() {
        let dev = "/Users/x/Library/Developer/Xcode/DerivedData/S/Build/Products/Debug/StillOn.app/Contents/MacOS/StillOn"
        XCTAssertEqual(HookExecutable.preferredPath(current: dev, installedExists: true),
                       HookExecutable.installedAppExecutable)
        XCTAssertEqual(HookExecutable.preferredPath(current: dev, installedExists: false), dev)
        let installed = "/Applications/Tools/StillOn.app/Contents/MacOS/StillOn"
        XCTAssertEqual(HookExecutable.preferredPath(current: installed, installedExists: true), installed)
    }

    func testAppleScriptEscaping() {
        XCTAssertEqual(AdministratorPowerClient.escapeForAppleScript(#"a"b\c"#), #"a\"b\\c"#)
    }
}
