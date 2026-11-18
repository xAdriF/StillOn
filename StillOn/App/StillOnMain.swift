import AppKit

/// Entry point. `@main` keeps startup on the main actor without any unsafe
/// executor assumptions.
///
/// StillOn also exposes one command-line entry point used by agent hooks:
///
///     StillOn --hook claude PreToolUse
///
/// That path never starts AppKit, never shows UI and always exits 0 so an agent
/// is never blocked by its own telemetry hook.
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
