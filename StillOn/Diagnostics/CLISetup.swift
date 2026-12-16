import Foundation
import ServiceManagement

/// Headless setup used by `StillOn --setup …`.
///
/// It exists so a fresh machine (or a script) can finish installation without
/// clicking through the UI, and so the privileged path can be verified without
/// pretending: it installs the helper, applies the closed-lid setting, reads it
/// back from `pmset`, then restores the previous value.
enum CLISetup {
    static func run(arguments: [String]) -> Int32 {
        guard let flag = arguments.firstIndex(of: "--setup"),
              arguments.count > flag + 1 else {
            printUsage()
            return 2
        }

        switch arguments[flag + 1].lowercased() {
        case "hooks":
            return setupHooks()
        case "closed-lid":
            return setupClosedLid()
        case "login-item":
            return setupLoginItem()
        case "restore-sleep":
            return restoreSleepSetting()
        case "all":
            let hooks = setupHooks()
            let lid = setupClosedLid()
            let login = setupLoginItem()
            return (hooks == 0 && lid == 0 && login == 0) ? 0 : 1
        default:
            printUsage()
            return 2
        }
    }

    private static func printUsage() {
        print("""
        Usage: StillOn --setup <hooks|closed-lid|login-item|restore-sleep|all>

          hooks       Install the documented Claude Code / Codex hooks so task
                      boundaries are exact (no administrator rights needed).
          closed-lid  Install the privileged helper and verify that the system
                      accepts the SleepDisabled setting, then restore it.
          login-item  Register StillOn to start at login (no admin rights).
          restore-sleep
                      Force SleepDisabled back to 0 (recovery; no prompt).
          all         All three, in that order.
        """)
    }

    // MARK: - Hooks

    private static func setupHooks() -> Int32 {
        print("▸ Agent hooks")

        guard let executable = Bundle.main.executableURL?.path else {
            print("  ✗ Could not locate the StillOn executable.")
            return 1
        }
        print("  binary: \(executable)")

        let claudeInstalled = FileManager.default.fileExists(atPath: ClaudeHookInstaller.settingsURL.path)
            || AgentInstallDetector.locate("claude") != nil

        if claudeInstalled {
            do {
                try ClaudeHookInstaller.install()
                print("  ✓ Claude Code hooks installed in \(ClaudeHookInstaller.settingsURL.path)")
                print("    A backup was kept next to it (*.json.stillon-backup).")
            } catch {
                print("  ✗ Claude Code hooks: \(error.localizedDescription)")
                return 1
            }
        } else {
            print("  – Claude Code not detected; skipped.")
        }

        if AgentInstallDetector.locate("opencode") != nil
            || FileManager.default.fileExists(atPath: FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".config/opencode").path) {
            do {
                try OpenCodePluginInstaller.install()
                print("  ✓ OpenCode plugin installed in \(OpenCodePluginInstaller.pluginURL.path)")
            } catch {
                print("  ✗ OpenCode plugin: \(error.localizedDescription)")
            }
        } else {
            print("  – OpenCode not detected; skipped.")
        }

        if FileManager.default.fileExists(atPath: CodexNotifyInstaller.configURL.path) {
            do {
                let installed = try CodexNotifyInstaller.install()
                print(installed
                      ? "  ✓ Codex notify hook installed."
                      : "  – Codex already has a notify command; left untouched.")
            } catch {
                print("  ✗ Codex notify: \(error.localizedDescription)")
            }
        }

        return 0
    }

    // MARK: - Recovery

    private static func restoreSleepSetting() -> Int32 {
        print("▸ Restore sleep setting")
        guard waitForHelper(timeout: 10) else {
            print("  ✗ Helper not reachable")
            return 1
        }
        guard setState(false) != nil else {
            print("  ✗ The helper did not answer")
            return 1
        }
        let value = PMSettingsProbe.sleepDisabled(fromPMSetOutput: runSync("/usr/bin/pmset", ["-g"]).output)
        print(value ? "  ✗ SleepDisabled is still 1" : "  ✓ SleepDisabled is 0")
        return value ? 1 : 0
    }

    // MARK: - Login item

    private static func setupLoginItem() -> Int32 {
        print("▸ Launch at login")
        let service = SMAppService.mainApp
        switch service.status {
        case .enabled:
            print("  ✓ Already enabled")
            return 0
        case .requiresApproval:
            print("  ! Approval pending in System Settings ▸ General ▸ Login Items")
            return 1
        default:
            break
        }
        do {
            try service.register()
            switch service.status {
            case .enabled:
                print("  ✓ Registered and enabled")
                return 0
            case .requiresApproval:
                print("  ! Registered; approve it in System Settings ▸ General ▸ Login Items")
                return 0
            default:
                print("  ! Registered; status is \(service.status.rawValue)")
                return 0
            }
        } catch {
            print("  ✗ \(error.localizedDescription)")
            return 1
        }
    }

    // MARK: - Closed lid

    private static func setupClosedLid() -> Int32 {
        print("▸ Closed-lid helper")

        guard runSync("/usr/bin/pmset", ["-g"]).output.contains("Currently in use") else {
            print("  ✗ This macOS build does not expose power settings.")
            return 1
        }

        if !HelperInstallerCommand.filesInstalled {
            guard FileManager.default.fileExists(atPath: HelperInstallerCommand.bundledHelperPath) else {
                print("  ✗ Bundled helper missing from \(HelperInstallerCommand.bundledHelperPath)")
                print("    Run this from an installed StillOn.app.")
                return 1
            }
            print("  Requesting administrator approval (a system dialog will appear)…")
            let script = HelperInstallerCommand.appleScript(
                shell: HelperInstallerCommand.installCommand,
                prompt: "StillOn installs a small helper that can change one power setting: keeping this Mac awake when the lid is closed. It is removed when you uninstall StillOn."
            )
            let result = runSync("/usr/bin/osascript", ["-e", script], timeout: 180)
            guard result.status == 0 else {
                print("  ✗ Installation failed or was cancelled.")
                if !result.output.isEmpty { print("    \(result.output.trimmingCharacters(in: .whitespacesAndNewlines))") }
                return 1
            }
            print("  ✓ Helper installed at \(HelperConstants.installedBinaryPath)")
        } else {
            print("  ✓ Helper already installed on disk")
        }

        guard waitForHelper(timeout: 20) else {
            print("  ✗ The helper was installed but did not answer over XPC.")
            print("    Try: sudo launchctl kickstart -k system/com.stillon.helper")
            return 1
        }
        print("  ✓ Helper reachable over XPC")

        guard let previous = readState() else {
            print("  ✗ The helper could not read the current sleep setting.")
            return 1
        }
        print("  Current SleepDisabled: \(previous ? "1" : "0")")

        var restored = false
        defer {
            if !restored {
                _ = setState(previous)
                print("  ↩︎ Restored SleepDisabled to \(previous ? "1" : "0")")
            }
        }

        print("  Applying SleepDisabled=1…")
        guard let engaged = setState(true), engaged else {
            print("  ✗ macOS did not accept SleepDisabled=1.")
            return 1
        }
        let readBack = PMSettingsProbe.sleepDisabled(fromPMSetOutput: runSync("/usr/bin/pmset", ["-g"]).output)
        guard readBack else {
            print("  ✗ Verification failed: pmset does not report SleepDisabled=1.")
            return 1
        }
        print("  ✓ Verified: `pmset -g` reports SleepDisabled 1")
        print("    The lid can now be closed without suspending the Mac.")

        // Restore immediately so this verification leaves the machine untouched.
        if setState(previous) != nil {
            restored = true
            let after = PMSettingsProbe.sleepDisabled(fromPMSetOutput: runSync("/usr/bin/pmset", ["-g"]).output)
            print(after == previous
                  ? "  ✓ Restored SleepDisabled to \(previous ? "1" : "0")"
                  : "  ! Could not verify restoration; check Settings ▸ Power.")
        }

        print("""

        PASS — the closed-lid mechanism works on this Mac.

        To use it: keep StillOn running, turn on Keep Mac Awake (or pick a timer),
        and choose a timer if you want a fixed session. StillOn holds
        SleepDisabled while protection is active and restores it afterwards.
        """)
        return 0
    }

    // MARK: - XPC helpers

    private static func waitForHelper(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        let client = HelperXPCClient()
        while Date() < deadline {
            if blocking({ try? await client.ping() }) != nil { return true }
            Thread.sleep(forTimeInterval: 0.4)
        }
        return false
    }

    private static func readState() -> Bool? {
        let client = HelperXPCClient()
        guard let value = blocking({ try? await client.getSleepDisabled() }) else { return nil }
        return value.0 ? value.1 : false
    }

    @discardableResult
    private static func setState(_ disabled: Bool) -> Bool? {
        let client = HelperXPCClient()
        return blocking { try? await client.setSleepDisabled(disabled, leaseSeconds: 30) }
    }

    /// Bridges an async XPC call into the synchronous CLI.
    private static func blocking<T>(_ operation: @escaping () async -> T?) -> T? {
        let semaphore = DispatchSemaphore(value: 0)
        let box = ValueBox<T>()
        Task.detached {
            box.value = await operation()
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 12)
        return box.value
    }

    // MARK: - Process helpers

    private struct ProcessResult {
        let status: Int32
        let output: String
    }

    private static func runSync(_ path: String, _ arguments: [String], timeout: TimeInterval = 30) -> ProcessResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return ProcessResult(status: -1, output: error.localizedDescription)
        }

        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        if process.isRunning { process.terminate() }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return ProcessResult(status: process.terminationStatus,
                             output: String(data: data, encoding: .utf8) ?? "")
    }
}

private final class ValueBox<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: T?

    var value: T? {
        get { lock.lock(); defer { lock.unlock() }; return storage }
        set { lock.lock(); storage = newValue; lock.unlock() }
    }
}
