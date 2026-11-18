import Foundation

/// Read-only view of the documented `pmset` power settings.
///
/// `SleepDisabled` is the single setting that determines whether closing the lid
/// puts the machine to sleep. It is readable by any user and writable only by
/// root, which is why StillOn needs a privileged helper for closed-lid work.
///
/// macOS only prints the key while it is enabled, so *absent* means **disabled**.
enum PMSettingsProbe {
    /// `true` only when the output explicitly contains `SleepDisabled 1`.
    /// Exposed separately so it can be unit tested without touching the machine.
    static func sleepDisabled(fromPMSetOutput output: String) -> Bool {
        for line in output.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let parts = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 2, parts[0].lowercased() == "sleepdisabled" else { continue }
            return parts[1] == "1"
        }
        return false
    }

    /// `pmset` prints this header for every successful `-g` invocation.
    static func looksLikeValidOutput(_ output: String) -> Bool {
        output.contains("Currently in use") || output.contains("SleepDisabled")
    }

    /// Parses the AC/battery line from `pmset -g batt` (used by the heartbeat
    /// verifier tooling, not by the app itself).
    static func isOnACPower(fromBatteryOutput output: String) -> Bool? {
        let lower = output.lowercased()
        if lower.contains("ac power") { return true }
        if lower.contains("battery power") { return false }
        return nil
    }

    /// Current value of `SleepDisabled`, or `nil` when `pmset` could not be read.
    static func currentSleepDisabled() async -> Bool? {
        let result = await CommandRunner.run("/usr/bin/pmset", ["-g"], timeout: 6)
        let output = result.stdout + result.stderr
        guard result.succeeded, looksLikeValidOutput(output) else { return nil }
        return sleepDisabled(fromPMSetOutput: output)
    }

    /// Whether this macOS build lets us read and apply the setting.
    static func isSupported() async -> Bool {
        let result = await CommandRunner.run("/usr/bin/pmset", ["-g"], timeout: 6)
        return result.succeeded && looksLikeValidOutput(result.stdout + result.stderr)
    }
}
