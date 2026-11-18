import Foundation
import Security

// MARK: - pmset access

/// The only privileged operation StillOn performs. Arguments are fixed; no
/// caller-supplied strings ever reach the process.
enum SleepSetting {
    static func read() -> (known: Bool, value: Bool, message: String) {
        let result = run(["/usr/bin/pmset", "-g"])
        guard result.status == 0 else {
            return (false, false, "pmset -g failed (\(result.status))")
        }
        let output = result.output
        guard output.contains("Currently in use") || output.contains("SleepDisabled") else {
            return (false, false, "unexpected pmset output")
        }
        for line in output.split(separator: "\n") {
            let parts = line.trimmingCharacters(in: .whitespaces)
                .split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count >= 2, parts[0].lowercased() == "sleepdisabled" {
                return (true, parts[1] == "1", "SleepDisabled=\(parts[1])")
            }
        }
        // Key is only printed while enabled.
        return (true, false, "SleepDisabled=0")
    }

    @discardableResult
    static func write(_ disabled: Bool) -> (success: Bool, message: String) {
        let value = disabled ? "1" : "0"
        let result = run(["/usr/bin/pmset", "-a", "disablesleep", value])
        let after = read()
        let ok = result.status == 0 && after.known && after.value == disabled
        return (ok, ok ? after.message : "pmset disablesleep \(value) failed: \(result.output)")
    }

    private static func run(_ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: arguments[0])
        process.arguments = Array(arguments.dropFirst())
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return (-1, error.localizedDescription)
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}

// MARK: - Runtime state

private struct HelperState: Codable {
    var engaged: Bool
    var previousSleepDisabled: Bool
    var updatedAt: Date
}

// MARK: - Lease bookkeeping

/// Owns the engaged flag and the safety lease. If the app stops renewing the
/// lease (crash, force quit, reboot), the helper restores normal sleep by
/// itself instead of leaving the Mac permanently altered.
final class LeaseController {
    private let queue = DispatchQueue(label: "com.stillon.helper.lease")
    private var engaged = false
    private var previousValue = false
    private var lastRenewal = Date.distantPast
    private var leaseSeconds = 120
    private var timer: DispatchSourceTimer?

    func start() {
        restoreOrphanedStateIfNeeded()

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 10, repeating: 10)
        timer.setEventHandler { [weak self] in self?.checkLease() }
        timer.resume()
        self.timer = timer
    }

    /// After a reboot or a helper restart the owning app may be gone. Give it a
    /// short grace period to reconnect, then put the machine back to normal.
    private func restoreOrphanedStateIfNeeded() {
        guard let data = FileManager.default.contents(atPath: HelperConstants.runtimeStatePath),
              let state = try? JSONDecoder().decode(HelperState.self, from: data),
              state.engaged else { return }

        queue.sync {
            engaged = true
            previousValue = state.previousSleepDisabled
            lastRenewal = Date()
            leaseSeconds = 90
        }
        NSLog("StillOnHelper: recovered engaged state; will restore in 90s unless a client reconnects")
    }

    func setEngaged(_ newValue: Bool, previous: Bool, lease: Int) {
        queue.sync {
            if newValue, !engaged {
                previousValue = previous
            }
            engaged = newValue
            lastRenewal = Date()
            leaseSeconds = max(30, min(lease, 3600))
            persist()
        }
        if !newValue {
            try? FileManager.default.removeItem(atPath: HelperConstants.runtimeStatePath)
        }
    }

    func renew(lease: Int) {
        queue.sync {
            lastRenewal = Date()
            leaseSeconds = max(30, min(lease, 3600))
        }
    }

    var isEngaged: Bool {
        queue.sync { engaged }
    }

    private func checkLease() {
        guard engaged else { return }
        let expired = Date().timeIntervalSince(lastRenewal) > Double(leaseSeconds) + 15
        guard expired else { return }

        NSLog("StillOnHelper: lease expired, restoring previous sleep setting")
        _ = SleepSetting.write(previousValue)
        engaged = false
        try? FileManager.default.removeItem(atPath: HelperConstants.runtimeStatePath)
    }

    private func persist() {
        let state = HelperState(engaged: engaged, previousSleepDisabled: previousValue, updatedAt: Date())
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: URL(fileURLWithPath: HelperConstants.runtimeStatePath), options: .atomic)
        }
    }

    func prepareUninstall() {
        queue.sync {
            if engaged { _ = SleepSetting.write(previousValue) }
            engaged = false
        }
        try? FileManager.default.removeItem(atPath: HelperConstants.runtimeStatePath)
    }
}

// MARK: - Service

final class HelperService: NSObject, StillOnHelperXPC {
    private let lease = LeaseController()

    func start() {
        lease.start()
    }

    func ping(_ reply: @escaping (String) -> Void) {
        reply(HelperConstants.version)
    }

    func getSleepDisabled(_ reply: @escaping (Bool, Int, String) -> Void) {
        let state = SleepSetting.read()
        reply(state.known, state.value ? 1 : 0, state.message)
    }

    func setSleepDisabled(_ disabled: Bool, leaseSeconds: Int, _ reply: @escaping (Bool, Int, String) -> Void) {
        let before = SleepSetting.read()
        let result = SleepSetting.write(disabled)
        if result.success {
            lease.setEngaged(disabled, previous: before.known ? before.value : false, lease: leaseSeconds)
        }
        let after = SleepSetting.read()
        reply(result.success, after.value ? 1 : 0, result.message)
    }

    func renewLease(_ seconds: Int, _ reply: @escaping (Bool) -> Void) {
        lease.renew(lease: seconds)
        reply(lease.isEngaged)
    }

    func uninstall(_ reply: @escaping (Bool, String) -> Void) {
        lease.prepareUninstall()
        reply(true, "Restored sleep settings. Removing helper.")
        // Detach: launchd tears the job down, then the files are deleted.
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
            let script = "sleep 1; /bin/launchctl bootout system/com.stillon.helper 2>/dev/null; "
                + "/bin/rm -f \(HelperConstants.installedPlistPath) \(HelperConstants.installedBinaryPath) \(HelperConstants.runtimeStatePath)"
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", script]
            try? process.run()
            DispatchQueue.global().asyncAfter(deadline: .now() + 3) { exit(0) }
        }
    }
}

// MARK: - Client validation

enum ClientValidator {
    static func isTrusted(pid: pid_t) -> Bool {
        guard pid > 0 else { return false }
        let attributes = [kSecGuestAttributePid: pid] as CFDictionary
        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &code) == errSecSuccess,
              let code else { return false }

        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess,
              let staticCode else { return false }

        var information: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation),
                                            &information) == errSecSuccess,
              let info = information as? [String: Any] else { return false }

        guard info[kSecCodeInfoIdentifier as String] as? String == HelperConstants.clientIdentifier else {
            NSLog("StillOnHelper: rejected client \(pid) with unexpected signing identifier")
            return false
        }

        // When the helper is signed by a team, require the client to match it.
        if let ownTeam = teamIdentifier(), !ownTeam.isEmpty {
            guard info[kSecCodeInfoTeamIdentifier as String] as? String == ownTeam else {
                NSLog("StillOnHelper: rejected client \(pid) with mismatched team identifier")
                return false
            }
        } else {
            // Ad-hoc build (development only). No team identifier is available;
            // the bundle identifier check above is the only signal we have.
            NSLog("StillOnHelper: accepting ad-hoc signed client \(pid) (development build)")
        }
        return true
    }

    private static func teamIdentifier() -> String? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation),
                                            &information) == errSecSuccess,
              let info = information as? [String: Any] else { return nil }
        return info[kSecCodeInfoTeamIdentifier as String] as? String
    }
}

final class ListenerDelegate: NSObject, NSXPCListenerDelegate {
    private let service = HelperService()

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        guard ClientValidator.isTrusted(pid: newConnection.processIdentifier) else { return false }
        newConnection.exportedInterface = NSXPCInterface(with: StillOnHelperXPC.self)
        newConnection.exportedObject = service
        newConnection.invalidationHandler = {
            NSLog("StillOnHelper: client disconnected")
        }
        newConnection.resume()
        return true
    }

    func start() {
        service.start()
    }
}

// MARK: - Entry point

let delegate = ListenerDelegate()
delegate.start()

let listener = NSXPCListener(machServiceName: HelperConstants.machService)
listener.delegate = delegate
listener.resume()

NSLog("StillOnHelper: listening on \(HelperConstants.machService)")
RunLoop.current.run()
