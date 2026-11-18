import Foundation

/// The XPC surface exposed by the privileged helper. Kept intentionally tiny:
/// it can read and write one documented power setting and nothing else.
///
/// This file is compiled into both StillOn and the helper. Keep the two copies
/// byte-identical except for this comment block.
@objc public protocol StillOnHelperXPC {
    /// Returns the helper version; also used as a reachability probe.
    func ping(_ reply: @escaping (String) -> Void)

    /// `known` is false when `pmset` could not be read. `value` is 0 or 1.
    func getSleepDisabled(_ reply: @escaping (Bool, Int, String) -> Void)

    /// Applies the setting and reports the value macOS reports afterwards.
    func setSleepDisabled(_ disabled: Bool, leaseSeconds: Int, _ reply: @escaping (Bool, Int, String) -> Void)

    /// Renews the safety lease so protection survives while the app is alive.
    func renewLease(_ seconds: Int, _ reply: @escaping (Bool) -> Void)

    /// Restores normal sleep, removes the launchd job and deletes the helper.
    func uninstall(_ reply: @escaping (Bool, String) -> Void)
}

enum HelperConstants {
    static let machService = "com.stillon.helper"
    static let clientIdentifier = "com.stillon.StillOn"
    static let version = "1.0.0"
    static let installedBinaryPath = "/Library/PrivilegedHelperTools/com.stillon.helper"
    static let installedPlistPath = "/Library/LaunchDaemons/com.stillon.helper.plist"
    static let runtimeStatePath = "/var/run/com.stillon.helper.state"
}
