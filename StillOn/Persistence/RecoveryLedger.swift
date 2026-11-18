import Foundation

/// Crash-safe record of any power setting StillOn changed.
///
/// Before touching `SleepDisabled`, StillOn writes what it found and what it
/// applied. If the app is force-quit, crashes or the Mac reboots, the next launch
/// can prove whether a change is still outstanding and put it back.
struct PowerLedger: Codable, Equatable, Sendable {
    var engaged: Bool
    var previousSleepDisabled: Bool
    var appliedSleepDisabled: Bool
    var startedAt: Date
    var channel: String
    var appVersion: String
}

enum RecoveryLedgerStore {
    static func load() -> PowerLedger? {
        guard let data = FileManager.default.contents(atPath: AppInfo.recoveryLedgerURL.path) else { return nil }
        return try? JSONDecoder().decode(PowerLedger.self, from: data)
    }

    static func save(_ ledger: PowerLedger) {
        AppInfo.prepareDirectories()
        guard let data = try? JSONEncoder().encode(ledger) else { return }
        try? data.write(to: AppInfo.recoveryLedgerURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600],
                                               ofItemAtPath: AppInfo.recoveryLedgerURL.path)
    }

    static func clear() {
        try? FileManager.default.removeItem(at: AppInfo.recoveryLedgerURL)
    }
}
