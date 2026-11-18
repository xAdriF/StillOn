import Foundation
import Observation
import Security
import ServiceManagement

enum HelperError: LocalizedError, Equatable {
    case notReachable
    case timeout
    case authorizationDenied
    case installationFailed(String)
    case settingFailed(String)
    case unsupported

    var errorDescription: String? {
        switch self {
        case .notReachable: String(localized: "The privileged helper is not running.")
        case .timeout: String(localized: "The privileged helper did not respond.")
        case .authorizationDenied: String(localized: "Administrator authorization was cancelled or denied.")
        case .installationFailed(let message): message
        case .settingFailed(let message): message
        case .unsupported: String(localized: "This Mac does not expose the closed-lid power setting.")
        }
    }
}

// MARK: - XPC client

/// Typed, timeout-guarded client for the helper. Every call creates a fresh
/// proxy so a crashed helper can be recovered on the next attempt.
final class HelperXPCClient {
    private var connection: NSXPCConnection?
    private let lock = NSLock()

    private func currentConnection() -> NSXPCConnection {
        lock.lock()
        defer { lock.unlock() }
        if let connection { return connection }
        let new = NSXPCConnection(machServiceName: HelperConstants.machService, options: [])
        new.remoteObjectInterface = NSXPCInterface(with: StillOnHelperXPC.self)
        new.invalidationHandler = { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.connection = nil
            self.lock.unlock()
        }
        new.interruptionHandler = { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.connection = nil
            self.lock.unlock()
        }
        new.resume()
        connection = new
        return new
    }

    func invalidate() {
        lock.lock()
        let existing = connection
        connection = nil
        lock.unlock()
        existing?.invalidate()
    }

    private func call<T>(timeout: TimeInterval = 6,
                         _ work: (StillOnHelperXPC, @escaping (T) -> Void) -> Void) async throws -> T {
        let connection = currentConnection()
        let box = ReplyBox<T>()
        return try await withCheckedThrowingContinuation { continuation in
            box.attach(continuation)
            let proxy = connection.remoteObjectProxyWithErrorHandler { error in
                box.fail(HelperError.notReachable)
                Log.helper.error("XPC error: \(error.localizedDescription, privacy: .public)")
            } as? StillOnHelperXPC
            guard let proxy else {
                box.fail(HelperError.notReachable)
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                box.fail(HelperError.timeout)
            }
            work(proxy) { value in box.succeed(value) }
        }
    }

    func ping() async throws -> String {
        try await call { proxy, done in proxy.ping { done($0) } }
    }

    /// Returns `(known, value)`.
    func getSleepDisabled() async throws -> (Bool, Bool) {
        try await call { proxy, done in
            proxy.getSleepDisabled { known, value, message in
                Log.helper.debug("helper state: \(message, privacy: .public)")
                done((known, value == 1))
            }
        }
    }

    func setSleepDisabled(_ disabled: Bool, leaseSeconds: Int) async throws -> Bool {
        try await call { proxy, done in
            proxy.setSleepDisabled(disabled, leaseSeconds: leaseSeconds) { ok, value, message in
                Log.helper.debug("helper set: ok=\(ok, privacy: .public) \(message, privacy: .public)")
                done(ok && value == (disabled ? 1 : 0))
            }
        }
    }

    func renewLease(_ seconds: Int) async throws -> Bool {
        try await call { proxy, done in proxy.renewLease(seconds) { done($0) } }
    }

    func uninstall() async throws -> String {
        try await call { proxy, done in proxy.uninstall { _, message in done(message) } }
    }
}

/// Thread-safe single-shot continuation holder.
private final class ReplyBox<T> {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Error>?
    private var finished = false

    func attach(_ continuation: CheckedContinuation<T, Error>) {
        lock.lock()
        self.continuation = continuation
        lock.unlock()
    }

    func succeed(_ value: T) {
        lock.lock()
        guard !finished, let continuation else { lock.unlock(); return }
        finished = true
        self.continuation = nil
        lock.unlock()
        continuation.resume(returning: value)
    }

    func fail(_ error: Error) {
        lock.lock()
        guard !finished, let continuation else { lock.unlock(); return }
        finished = true
        self.continuation = nil
        lock.unlock()
        continuation.resume(throwing: error)
    }
}

// MARK: - Administrator fallback

/// Last-resort path for Macs where the helper cannot be installed (for example
/// a managed Mac that blocks background items). It performs exactly one
/// documented transition with a single SecurityAgent prompt.
enum AdministratorPowerClient {
    static func setSleepDisabled(_ disabled: Bool) async -> Bool {
        let value = disabled ? "1" : "0"
        let command = "/usr/bin/pmset -a disablesleep \(value)"
        let purpose = disabled
            ? "keep this Mac awake with the lid closed"
            : "restore normal sleep settings"
        let script = "do shell script \"\(escapeForAppleScript(command))\" "
            + "with administrator privileges "
            + "with prompt \"StillOn needs administrator access to \(purpose).\""
        let result = await CommandRunner.run("/usr/bin/osascript", ["-e", script], timeout: 120)
        if !result.succeeded {
            Log.helper.error("administrator authorization failed: \(result.stderr, privacy: .public)")
            return false
        }
        return true
    }

    static func escapeForAppleScript(_ string: String) -> String {
        string.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}

// MARK: - Manager

@MainActor
@Observable
final class PrivilegedHelperManager {
    private(set) var capability: ClosedLidCapability = .needsInstall
    private(set) var channel: PrivilegedChannel?
    private(set) var isInstalled = false
    private(set) var needsApproval = false
    private(set) var isWorking = false

    private let client = HelperXPCClient()
    private var smService: SMAppService { SMAppService.daemon(plistName: AppInfo.helperPlistName) }

    var helperInstalledOnDisk: Bool {
        FileManager.default.fileExists(atPath: HelperConstants.installedBinaryPath)
            && FileManager.default.fileExists(atPath: HelperConstants.installedPlistPath)
    }

    /// Probes, in order: SMAppService helper, installed helper, installability.
    func refreshCapability() async {
        guard await PMSettingsProbe.isSupported() else {
            capability = .unavailable(reason: String(localized: "This version of macOS does not report the SleepDisabled power setting. Closing the lid will always put this Mac to sleep."))
            channel = nil
            isInstalled = false
            return
        }

        if smService.status == .enabled {
            if (try? await client.ping()) != nil {
                setReady(.appService)
                needsApproval = false
                return
            }
        }

        if smService.status == .requiresApproval {
            needsApproval = true
            channel = nil
            isInstalled = false
            capability = .needsInstall
            return
        }
        needsApproval = false

        if helperInstalledOnDisk, (try? await client.ping()) != nil {
            setReady(.legacyHelper)
            return
        }

        if helperInstalledOnDisk {
            // Binary is present but launchd has not started it: try a bootstrap.
            if await bootstrapInstalledHelper() {
                setReady(.legacyHelper)
                return
            }
            capability = .failed(reason: String(localized: "The privileged helper is installed but not responding. Reinstall it from Settings ▸ Power."))
            channel = nil
            isInstalled = true
            return
        }

        isInstalled = false
        channel = nil
        capability = .needsInstall
    }

    private func setReady(_ channel: PrivilegedChannel) {
        self.channel = channel
        self.isInstalled = true
        self.capability = .ready(channel: channel)
    }

    /// Installs the helper. Prefers the ServiceManagement path (signed builds),
    /// then the XPC helper installed with one administrator authorization.
    /// Returns the channel that actually worked.
    @discardableResult
    func install() async throws -> PrivilegedChannel {
        guard !isWorking else { throw HelperError.installationFailed(String(localized: "Installation already in progress.")) }
        isWorking = true
        defer { isWorking = false }

        if smService.status == .requiresApproval {
            needsApproval = true
            throw HelperError.installationFailed(String(localized: "Approve StillOn in System Settings ▸ General ▸ Login Items & Extensions, then try again."))
        }

        // 1. Modern path: only possible with a real team signature.
        if Self.hasTeamIdentifier {
            do {
                try smService.register()
                if await waitForHelper(timeout: 20) {
                    setReady(.appService)
                    return .appService
                }
            } catch {
                Log.helper.warning("SMAppService registration failed: \(error.localizedDescription, privacy: .public)")
            }
        } else {
            Log.helper.info("Ad-hoc build: using the administrator-authorized helper path")
        }

        // 2. Bundled helper installed by a single administrator authorization.
        let installed = await installLegacyHelper()
        guard installed else { throw HelperError.authorizationDenied }
        if await waitForHelper(timeout: 25) {
            setReady(.legacyHelper)
            return .legacyHelper
        }

        // 3. The helper is running but slow to start.
        await refreshCapability()
        if case .ready(let channel) = capability { return channel }
        throw HelperError.installationFailed(String(localized: "The helper was installed but did not start. Restart your Mac and try again."))
    }

    private func waitForHelper(timeout: TimeInterval) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if (try? await client.ping()) != nil { return true }
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
        return false
    }

    /// `SMAppService.daemon` requires a real team signature. Ad-hoc builds
    /// (`TeamIdentifier=not set`) can never register, so they use the
    /// administrator-authorized helper instead.
    private static var hasTeamIdentifier: Bool {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return false }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return false }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation),
                                            &information) == errSecSuccess,
              let info = information as? [String: Any],
              let team = info[kSecCodeInfoTeamIdentifier as String] as? String else { return false }
        return !team.isEmpty
    }

    private func installLegacyHelper() async -> Bool {
        guard FileManager.default.fileExists(atPath: HelperInstallerCommand.bundledHelperPath) else {
            Log.helper.error("bundled helper binary missing")
            return false
        }
        guard FileManager.default.fileExists(atPath: HelperInstallerCommand.bundledPlistPath) else {
            Log.helper.error("standalone launchd plist missing")
            return false
        }

        let script = HelperInstallerCommand.appleScript(
            shell: HelperInstallerCommand.installCommand,
            prompt: String(localized: "StillOn installs a small helper that can change one power setting: keeping this Mac awake when the lid is closed. It is removed when you uninstall StillOn.")
        )

        let result = await CommandRunner.run("/usr/bin/osascript", ["-e", script], timeout: 180)
        if !result.succeeded {
            Log.helper.error("helper installation failed: \(result.stderr, privacy: .public)")
            return false
        }
        Log.helper.info("privileged helper installed at \(HelperConstants.installedBinaryPath, privacy: .public)")
        return true
    }

    private func bootstrapInstalledHelper() async -> Bool {
        let result = await CommandRunner.run("/bin/launchctl",
                                             ["bootstrap", "system", HelperConstants.installedPlistPath],
                                             timeout: 10)
        if !result.succeeded {
            Log.helper.debug("bootstrap: \(result.stderr, privacy: .public)")
        }
        return await waitForHelper(timeout: 6)
    }

    /// Applies the setting and independently verifies it via `pmset -g`.
    ///
    /// `allowPrompt` must be false for release, heartbeat and recovery paths:
    /// a password dialog must never appear because the helper is temporarily
    /// unavailable. In that case the helper's lease restores the setting.
    func setSleepDisabled(_ disabled: Bool, leaseSeconds: Int, allowPrompt: Bool = true) async throws -> Bool {
        if channel == nil || !isInstalled {
            if case .needsInstall = capability, allowPrompt {
                try await install()
            } else if !allowPrompt {
                throw HelperError.notReachable
            }
        }

        if let channel, channel != .administratorPrompt {
            do {
                let ok = try await client.setSleepDisabled(disabled, leaseSeconds: leaseSeconds)
                if ok {
                    let verified = await PMSettingsProbe.currentSleepDisabled()
                    return verified == disabled
                }
            } catch {
                Log.helper.warning("helper call failed: \(error.localizedDescription, privacy: .public)")
                await refreshCapability()
                if case .ready = capability, let refreshed = self.channel {
                    _ = refreshed
                    if let ok = try? await client.setSleepDisabled(disabled, leaseSeconds: leaseSeconds), ok {
                        let verified = await PMSettingsProbe.currentSleepDisabled()
                        return verified == disabled
                    }
                }
            }
        }

        // Fallback: one administrator prompt per transition, never implicitly.
        guard allowPrompt else { throw HelperError.notReachable }
        let authorized = await AdministratorPowerClient.setSleepDisabled(disabled)
        guard authorized else { throw HelperError.authorizationDenied }
        if disabled {
            self.channel = .administratorPrompt
            self.capability = .ready(channel: .administratorPrompt)
            self.isInstalled = true
        }
        let verified = await PMSettingsProbe.currentSleepDisabled()
        return verified == disabled
    }

    func renewLease(_ seconds: Int) async -> Bool {
        guard channel != nil, channel != .administratorPrompt else { return true }
        do {
            return try await client.renewLease(seconds)
        } catch {
            Log.helper.warning("lease renewal failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Full removal: restores sleep, removes the daemon, deletes the binary.
    func uninstall() async -> Bool {
        do { _ = try await client.uninstall() } catch {
            Log.helper.notice("helper uninstall via XPC failed, falling back: \(error.localizedDescription, privacy: .public)")
        }

        if smService.status != .notRegistered && smService.status != .notFound {
            try? await smService.unregister()
        }

        if helperInstalledOnDisk {
            let script = HelperInstallerCommand.appleScript(
                shell: HelperInstallerCommand.uninstallCommand,
                prompt: String(localized: "StillOn will remove its privileged helper and restore normal sleep settings.")
            )
            let result = await CommandRunner.run("/usr/bin/osascript", ["-e", script], timeout: 120)
            if !result.succeeded { return false }
        }

        client.invalidate()
        channel = nil
        isInstalled = false
        await refreshCapability()
        return true
    }

}
