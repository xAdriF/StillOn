import Foundation

/// Headless diagnostics used by `StillOn --diagnostics` and by the physical
/// test script. It never starts AppKit and prints only machine-level facts —
/// no prompts, project names or file contents.
enum CLIDiagnostics {
    static func run() -> Int32 {
        let semaphore = DispatchSemaphore(value: 0)
        var report = ""

        Task.detached {
            report = await buildReport()
            semaphore.signal()
        }
        semaphore.wait()

        FileHandle.standardOutput.write(Data(report.utf8))
        return 0
    }

    private static func buildReport() async -> String {
        var lines: [String] = []
        lines.append("StillOn \(AppInfo.versionDisplay) — diagnostics")
        lines.append("macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        #if arch(arm64)
        lines.append("Architecture arm64")
        #else
        lines.append("Architecture x86_64")
        #endif
        lines.append("")

        let sleepDisabled = await PMSettingsProbe.currentSleepDisabled()
        let supported = await PMSettingsProbe.isSupported()
        lines.append("Power")
        lines.append("  SleepDisabled          : \(sleepDisabled.map { $0 ? "1 (set)" : "0" } ?? "unreadable")")
        lines.append("  pmset supported        : \(supported ? "yes" : "no")")
        lines.append("  helper on disk         : \(helperInstalled ? "yes" : "no")")
        lines.append("  helper state file      : \(FileManager.default.fileExists(atPath: HelperConstants.runtimeStatePath) ? "present" : "absent")")
        if let ledger = RecoveryLedgerStore.load() {
            lines.append("  journaled session      : engaged=\(ledger.engaged) previous=\(ledger.previousSleepDisabled) since=\(ledger.startedAt)")
        } else {
            lines.append("  journaled session      : none")
        }
        lines.append("  clamshell state        : \(LidStateReader.current().isClosed ? "closed" : "open"), causes sleep: \(LidStateReader.current().causesSleep ? "yes" : "no")")
        lines.append("")

        lines.append("Agents")
        let descriptors = ProviderRegistry.builtins
        let processes = ProcessScanner().scan(descriptors: descriptors)
        for descriptor in descriptors {
            let matches = processes.filter { $0.providerKey == descriptor.key }
            let installed = descriptor.executableNames.first
                .flatMap { AgentInstallDetector.locate($0) } != nil
            let hook = HookInstallation.isInstalled(descriptor.id)
            let hookText = hook ? "yes"
                : HookInstallation.needsRepair(descriptor.id) ? "broken (its StillOn binary is missing)" : "no"
            lines.append("  \(descriptor.displayName)")
            lines.append("    installed            : \(installed ? "yes" : "no")")
            lines.append("    hook installed       : \(hookText)")
            lines.append("    processes            : \(matches.isEmpty ? "none" : matches.map { "pid \($0.pid)" }.joined(separator: ", "))")
        }
        lines.append("")

        lines.append("Paths")
        lines.append("  support                : \(AppInfo.supportDirectory.path)")
        lines.append("  agent events           : \(AppInfo.agentEventsDirectory.path)")
        lines.append("  hooks                  : \(ClaudeHookInstaller.settingsURL.path)")
        lines.append("")

        lines.append("Environment")
        lines.append("  code signature         : \(signatureDescription())")
        return lines.joined(separator: "\n") + "\n"
    }

    private static var helperInstalled: Bool {
        FileManager.default.fileExists(atPath: HelperConstants.installedBinaryPath)
            && FileManager.default.fileExists(atPath: HelperConstants.installedPlistPath)
    }

    private static func signatureDescription() -> String {
        let selfPath = Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["-dv", selfPath]
        let pipe = Pipe()
        process.standardError = pipe
        process.standardOutput = pipe
        guard (try? process.run()) != nil else { return "unknown" }
        process.waitUntilExit()
        let output = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        if output.contains("Signature=adhoc") { return "ad-hoc (development)" }
        if output.contains("TeamIdentifier=not set") { return "signed without team" }
        return "signed"
    }
}
