import Foundation

/// Static identity and filesystem locations for StillOn.
///
/// Everything StillOn writes lives inside a single Application Support folder so
/// that uninstalling is a matter of deleting one directory (see `uninstallNotes`).
enum AppInfo {
    static let bundleIdentifier = "com.stillon.StillOn"
    static let helperLabel = "com.stillon.helper"
    static let helperMachService = "com.stillon.helper"
    static let helperPlistName = "com.stillon.helper.plist"
    static let loginItemIdentifier = "com.stillon.StillOn.login"

    static let authorName = "Adrián Fernández Murias"
    static let authorURL = URL(string: "https://github.com/xAdriF")!
    static let repositoryURL = URL(string: "https://github.com/xAdriF/StillOn")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    static var versionDisplay: String { "\(version) (\(build))" }

    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    static var isDebugBuild: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    /// Base folder for all mutable StillOn state. Per-user.
    static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("StillOn", isDirectory: true)
    }

    static var agentEventsDirectory: URL {
        supportDirectory.appendingPathComponent("AgentEvents", isDirectory: true)
    }

    static var hooksDirectory: URL {
        supportDirectory.appendingPathComponent("Hooks", isDirectory: true)
    }

    static var stateDirectory: URL {
        supportDirectory.appendingPathComponent("State", isDirectory: true)
    }

    static var recoveryLedgerURL: URL {
        stateDirectory.appendingPathComponent("power-ledger.json")
    }

    static var privilegeStateURL: URL {
        stateDirectory.appendingPathComponent("privileged-helper.json")
    }

    /// Installed by the helper daemon (root-owned) as a last-resort marker.
    static let helperStatePath = "/var/run/com.stillon.helper.state"

    /// Creates the directory tree with user-only permissions.
    @discardableResult
    static func prepareDirectories() -> URL {
        let manager = FileManager.default
        try? manager.createDirectory(at: agentEventsDirectory, withIntermediateDirectories: true,
                                     attributes: [.posixPermissions: 0o700])
        try? manager.createDirectory(at: hooksDirectory, withIntermediateDirectories: true,
                                     attributes: [.posixPermissions: 0o700])
        try? manager.createDirectory(at: stateDirectory, withIntermediateDirectories: true,
                                     attributes: [.posixPermissions: 0o700])
        return supportDirectory
    }
}
