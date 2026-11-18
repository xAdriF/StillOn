import Foundation

/// Fixed command used to install the privileged helper. Shared by the app and
/// the headless `--setup` CLI so there is exactly one definition.
enum HelperInstallerCommand {
    static var bundledHelperPath: String {
        Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/LaunchDaemons/com.stillon.helper").path
    }

    static var bundledPlistPath: String {
        Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/LaunchDaemons/com.stillon.helper.standalone.plist").path
    }

    static var filesInstalled: Bool {
        FileManager.default.fileExists(atPath: HelperConstants.installedBinaryPath)
            && FileManager.default.fileExists(atPath: HelperConstants.installedPlistPath)
    }

    static var installCommand: String {
        [
            "/usr/bin/install -d -o root -g wheel -m 755 /Library/PrivilegedHelperTools",
            "/usr/bin/install -o root -g wheel -m 755 \(shellQuote(bundledHelperPath)) \(HelperConstants.installedBinaryPath)",
            "/usr/bin/install -o root -g wheel -m 644 \(shellQuote(bundledPlistPath)) \(HelperConstants.installedPlistPath)",
            "/bin/launchctl bootout system/com.stillon.helper >/dev/null 2>&1 || true",
            "/bin/launchctl bootstrap system \(HelperConstants.installedPlistPath)",
            "/bin/launchctl enable system/com.stillon.helper"
        ].joined(separator: "; ")
    }

    static var uninstallCommand: String {
        [
            "/bin/launchctl bootout system/com.stillon.helper >/dev/null 2>&1 || true",
            "/bin/rm -f \(HelperConstants.installedPlistPath) \(HelperConstants.installedBinaryPath) \(HelperConstants.runtimeStatePath)"
        ].joined(separator: "; ")
    }

    static func appleScript(shell: String, prompt: String) -> String {
        "do shell script \"\(AdministratorPowerClient.escapeForAppleScript(shell))\" "
            + "with administrator privileges with prompt \"\(AdministratorPowerClient.escapeForAppleScript(prompt))\""
    }

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
