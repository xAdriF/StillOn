import XCTest
@testable import StillOn

final class ProcessClassificationTests: XCTestCase {
    private let descriptors = ProviderRegistry.builtins

    func testDirectExecutableMatch() {
        let result = ProcessScanner.classify(executableName: "claude",
                                             path: "/Users/me/.local/bin/claude",
                                             arguments: ["/Users/me/.local/bin/claude"],
                                             descriptors: descriptors)
        XCTAssertEqual(result, .claudeCode)
    }

    func testNodeLaunchedClaudeCodeIsDetectedByArgv() {
        let result = ProcessScanner.classify(
            executableName: "node",
            path: "/opt/homebrew/bin/node",
            arguments: ["node",
                        "/Users/me/.claude/local/node_modules/@anthropic-ai/claude-code/cli.js"],
            descriptors: descriptors)
        XCTAssertEqual(result, .claudeCode)
    }

    func testCodexIsDetected() {
        XCTAssertEqual(ProcessScanner.classify(executableName: "codex",
                                               path: "/usr/local/bin/codex",
                                               arguments: ["codex"],
                                               descriptors: descriptors), .codex)
    }

    func testGeminiIsDetected() {
        XCTAssertEqual(ProcessScanner.classify(executableName: "gemini",
                                               path: "/usr/local/bin/gemini",
                                               arguments: ["gemini"],
                                               descriptors: descriptors), .gemini)
    }

    func testOpenCodeIsDetected() {
        XCTAssertEqual(ProcessScanner.classify(executableName: "opencode",
                                               path: "/Users/me/.opencode/bin/opencode",
                                               arguments: ["opencode"],
                                               descriptors: descriptors), .opencode)
    }

    func testUnrelatedProcessIsIgnored() {
        XCTAssertNil(ProcessScanner.classify(executableName: "zsh",
                                             path: "/bin/zsh",
                                             arguments: ["zsh"],
                                             descriptors: descriptors))
        XCTAssertNil(ProcessScanner.classify(executableName: "node",
                                             path: "/usr/bin/node",
                                             arguments: ["node", "server.js"],
                                             descriptors: descriptors))
        XCTAssertNil(ProcessScanner.classify(executableName: "python3",
                                             path: "/usr/bin/python3",
                                             arguments: ["python3", "script.py"],
                                             descriptors: descriptors))
    }

    func testDesktopAppsAreNotTheirCLIs() {
        // Claude desktop app.
        XCTAssertNil(ProcessScanner.classify(executableName: "Claude",
                                             path: "/Applications/Claude.app/Contents/MacOS/Claude",
                                             arguments: [], descriptors: descriptors))
        // ChatGPT's bundled Codex helpers.
        XCTAssertNil(ProcessScanner.classify(
            executableName: "Codex (Aperitif Renderer)",
            path: "/Applications/ChatGPT.app/Contents/Frameworks/Codex Framework.framework/Versions/1/Helpers/Codex (Aperitif Renderer).app/Contents/MacOS/Codex (Aperitif Renderer)",
            arguments: [], descriptors: descriptors))
        XCTAssertNil(ProcessScanner.classify(
            executableName: "codex-code-mode-host",
            path: "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex-code-mode-host",
            arguments: [], descriptors: descriptors))
        // A node runtime that merely lives under a "Codex" folder.
        XCTAssertNil(ProcessScanner.classify(
            executableName: "node",
            path: "/Users/me/Library/Application Support/Codex/runtime/bin/node",
            arguments: ["/Users/me/Library/Application Support/Codex/runtime/bin/node",
                        "/Users/me/Library/Application Support/Codex/runtime/node_modules/@oai/artifact-tool/dist/host-daemon.mjs"],
            descriptors: descriptors))
    }

    func testBundledCLIsAreStillDetected() {
        // Claude Code shipped inside the desktop app keeps its lowercase name.
        XCTAssertEqual(ProcessScanner.classify(
            executableName: "claude",
            path: "/Users/me/Library/Application Support/Claude/claude-code/claude.app/Contents/MacOS/claude",
            arguments: [], descriptors: descriptors), .claudeCode)
        // npm-installed Codex runs through node.
        XCTAssertEqual(ProcessScanner.classify(
            executableName: "node",
            path: "/opt/homebrew/bin/node",
            arguments: ["node", "/opt/homebrew/bin/codex"],
            descriptors: descriptors), .codex)
    }

    func testStillOnAndHelperAreNeverAgents() {
        XCTAssertNil(ProcessScanner.classify(executableName: "stillon",
                                             path: "/Applications/StillOn.app/Contents/MacOS/StillOn",
                                             arguments: ["StillOn"],
                                             descriptors: descriptors))
        XCTAssertNil(ProcessScanner.classify(executableName: "com.stillon.helper",
                                             path: "/Library/PrivilegedHelperTools/com.stillon.helper",
                                             arguments: ["com.stillon.helper"],
                                             descriptors: descriptors))
    }

    func testCustomProviderMatching() {
        let custom = CustomAgentDefinition(name: "My Agent", executableName: "my-agent")
        let all = ProviderRegistry.all(custom: [custom])
        let result = ProcessScanner.classify(executableName: "my-agent",
                                             path: "/usr/local/bin/my-agent",
                                             arguments: ["my-agent", "--model", "x"],
                                             descriptors: all)
        XCTAssertEqual(result, .custom("My Agent"))
    }

    func testProviderKeysRoundTrip() {
        for identifier: AgentProviderID in [.claudeCode, .codex, .gemini, .opencode,
                                             .githubCopilot, .cursor, .aider, .qwen,
                                             .amazonQ, .goose, .amp, .crush, .droid,
                                             .custom("My Agent")] {
            XCTAssertEqual(AgentProviderID(key: identifier.key), identifier)
        }
        XCTAssertNil(AgentProviderID(key: "unknown"))
    }

    func testNanosecondConversionIsSafe() {
        XCTAssertEqual(ProcessScanner.nanoseconds(fromTicks: 3, nanosPerTick: 125.0 / 3.0), 125)
        XCTAssertEqual(ProcessScanner.nanoseconds(fromTicks: UInt64.max, nanosPerTick: 41.6), 0)
        XCTAssertEqual(ProcessScanner.nanoseconds(fromTicks: 10, nanosPerTick: .nan), 0)
        XCTAssertEqual(ProcessScanner.nanoseconds(fromTicks: 10, nanosPerTick: .infinity), 0)
    }
}
