import AppKit

/// Entry point. `@main` keeps startup on the main actor without any unsafe
/// executor assumptions.
///
/// StillOn also has command-line entry points. Agent hooks use
///
///     StillOn --hook claude PreToolUse
///
/// which never starts AppKit, never shows UI and always exits 0 so an agent is
/// never blocked by its own telemetry hook. `--on [duration]`, `--off` and
/// `--status` control the running app (see `CLIControl`).
@main
enum StillOnMain {
    @MainActor
    static func main() {
        if HookRunner.isHookInvocation {
            exit(HookRunner.run())
        }

        if CommandLine.arguments.contains("--diagnostics") {
            exit(CLIDiagnostics.run())
        }

        if CommandLine.arguments.contains("--setup") {
            exit(CLISetup.run(arguments: CommandLine.arguments))
        }

        if CLIControl.isControlInvocation(CommandLine.arguments) {
            exit(CLIControl.run(arguments: CommandLine.arguments))
        }

        #if DEBUG
        if getenv("STILLON_TRAP_TRACE") != nil {
            signal(SIGABRT) { _ in
                let trace = Thread.callStackSymbols.joined(separator: "\n")
                FileHandle.standardError.write(Data(("TRAP\n" + trace + "\n").utf8))
                exit(134)
            }
        }
        #endif

        NSLog("StillOn: launching \(AppInfo.versionDisplay)")

        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        application.run()
    }
}
