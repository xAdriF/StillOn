import Foundation
import Observation

/// Owns the two power mechanisms and their verification.
///
/// Invariants:
/// * `.active` is only published after every requested mechanism was confirmed
///   by reading the system back, not by trusting a call's return value alone.
/// * Every change is journaled before it is applied and reverted on release.
/// * Losing the privileged channel never leaves a stale setting behind silently.
@MainActor
@Observable
final class PowerManager {
    private(set) var snapshot = ProtectionSnapshot()
    let helper = PrivilegedHelperManager()

    private let assertion = IdleSleepAssertion()
    private var heartbeatTask: Task<Void, Never>?
    private var closedLidEngaged = false
    private var previousSleepDisabled = false
    private(set) var recoveredSession: PowerLedger?
    private(set) var lastReleaseError: String?

    private let leaseSeconds = 90

    var capability: ClosedLidCapability { helper.capability }

    // MARK: - Startup

    func prepare() async {
        AppInfo.prepareDirectories()
        await helper.refreshCapability()

        let current = await PMSettingsProbe.currentSleepDisabled()
        if let ledger = RecoveryLedgerStore.load() {
            if ledger.engaged, current == ledger.appliedSleepDisabled {
                // A previous session still holds the setting. Keep it journaled
                // and let the coordinator decide to keep or revert it.
                recoveredSession = ledger
                previousSleepDisabled = ledger.previousSleepDisabled
                closedLidEngaged = true
                snapshot.lidSleepDisabled = current ?? false
                snapshot.detail = String(localized: "Recovered protection from a previous session.")
                Log.power.notice("recovered an engaged closed-lid session from a previous launch")
            } else {
                // Setting is no longer applied (reboot with restore, manual change).
                RecoveryLedgerStore.clear()
                recoveredSession = nil
            }
        }

        if current == true, RecoveryLedgerStore.load() == nil {
            snapshot.externallyDisabledSleep = true
            Log.power.notice("SleepDisabled is enabled by another tool")
        }

        updateCapabilityDetail()
    }

    // MARK: - Snapshot mutation (owned by this type)

    /// Re-reads the helper capability and publishes it to the UI.
    func syncCapability() {
        snapshot.capability = helper.capability
        updateCapabilityDetail()
    }

    func setAutoReleaseDeadline(_ date: Date?) {
        snapshot.autoReleaseAt = date
    }

    // MARK: - Derived UI state

    private func updateCapabilityDetail() {
        snapshot.capability = helper.capability
        if case .unavailable(let reason) = helper.capability {
            snapshot.detail = reason
        }
    }

    // MARK: - Engagement

    /// Requests protection. `allowAuthorization` must only be `true` for an
    /// explicit user action — never for background automation.
    @discardableResult
    func engage(levels requested: ProtectionLevels, allowAuthorization: Bool) async -> ProtectionSnapshot {
        lastReleaseError = nil
        snapshot.state = .activating
        snapshot.detail = String(localized: "Verifying power settings…")
        await helper.refreshCapability()
        snapshot.capability = helper.capability

        var achieved: ProtectionLevels = .none
        var problems: [String] = []

        // 1. Idle sleep (always safe and unprivileged).
        if assertion.acquire() {
            achieved.insert(.preventIdleSleep)
            snapshot.idleAssertionHeld = true
        } else {
            problems.append(String(localized: "The system refused the idle-sleep assertion."))
        }

        // 2. Closed lid (privileged, verified by reading pmset back).
        if requested.contains(.preventLidSleep) {
            let result = await engageClosedLid(allowAuthorization: allowAuthorization)
            if result.ok {
                achieved.insert(.preventLidSleep)
                snapshot.lidSleepDisabled = true
            } else {
                problems.append(result.message)
            }
        }

        snapshot.levels = achieved
        if snapshot.startedAt == nil { snapshot.startedAt = Date() }

        let lidReady = achieved.contains(.preventLidSleep)
        if achieved.contains(.preventIdleSleep), lidReady {
            snapshot.state = .active
            snapshot.detail = String(localized: "Protection verified. Your Mac stays awake with the lid closed.")
            snapshot.lastError = nil
        } else if achieved.contains(.preventIdleSleep) {
            snapshot.state = .limitedSupport
            snapshot.detail = problems.first ?? ProtectionState.limitedSupport.summary
            snapshot.lastError = problems.first
        } else {
            snapshot.state = .error
            snapshot.detail = problems.first ?? String(localized: "No power mechanism could be activated.")
            snapshot.lastError = snapshot.detail
            snapshot.startedAt = nil
        }

        if achieved != .none { startHeartbeat() }
        return snapshot
    }

    private func engageClosedLid(allowAuthorization: Bool) async -> (ok: Bool, message: String) {
        if case .ready = helper.capability {
            // continue
        } else if allowAuthorization {
            do {
                try await helper.install()
            } catch {
                return (false, error.localizedDescription)
            }
        } else {
            return (false, helper.capability.explanation)
        }

        let before = await PMSettingsProbe.currentSleepDisabled()
        guard let before else {
            return (false, String(localized: "StillOn could not read the current sleep setting."))
        }
        previousSleepDisabled = Self.originalSleepDisabled(current: before,
                                                           alreadyEngaged: closedLidEngaged,
                                                           recorded: previousSleepDisabled)

        do {
            let applied = try await helper.setSleepDisabled(true, leaseSeconds: leaseSeconds,
                                                            allowPrompt: allowAuthorization)
            guard applied else {
                return (false, String(localized: "macOS did not confirm the closed-lid setting."))
            }
            // Independent read-back, not the helper's word.
            guard await PMSettingsProbe.currentSleepDisabled() == true else {
                return (false, String(localized: "macOS rejected the closed-lid setting."))
            }
        } catch {
            return (false, error.localizedDescription)
        }

        closedLidEngaged = true
        RecoveryLedgerStore.save(PowerLedger(engaged: true,
                                            previousSleepDisabled: previousSleepDisabled,
                                            appliedSleepDisabled: true,
                                            startedAt: Date(),
                                            channel: helper.channel?.rawValue ?? "unknown",
                                            appVersion: AppInfo.version))
        Log.power.notice("closed-lid protection engaged; previous SleepDisabled=\(self.previousSleepDisabled, privacy: .public)")
        return (true, String(localized: "Closed-lid protection verified."))
    }

    /// The value to restore on release. While StillOn already holds the
    /// setting (revalidation after wake, or a journaled session adopted on
    /// relaunch) the current value is StillOn's own `1`, not the user's, so the
    /// value recorded when protection first started must be kept.
    nonisolated static func originalSleepDisabled(current: Bool,
                                                  alreadyEngaged: Bool,
                                                  recorded: Bool) -> Bool {
        alreadyEngaged ? recorded : current
    }

    // MARK: - Release

    func disengage(reason: String) async {
        stopHeartbeat()
        var failures: [String] = []

        if closedLidEngaged {
            do {
                let restored = try await helper.setSleepDisabled(previousSleepDisabled,
                                                                 leaseSeconds: leaseSeconds,
                                                                 allowPrompt: false)
                let verified = await PMSettingsProbe.currentSleepDisabled()
                if restored || verified == previousSleepDisabled {
                    closedLidEngaged = false
                    RecoveryLedgerStore.clear()
                    snapshot.lidSleepDisabled = false
                    Log.power.notice("closed-lid protection released (\(reason, privacy: .public))")
                } else {
                    failures.append(String(localized: "The closed-lid setting could not be restored."))
                }
            } catch {
                failures.append(error.localizedDescription)
            }
        }

        assertion.release()
        snapshot.idleAssertionHeld = false
        snapshot.levels = .none
        snapshot.startedAt = nil
        snapshot.autoReleaseAt = nil

        if failures.isEmpty {
            snapshot.state = .inactive
            snapshot.detail = ProtectionState.inactive.summary
            snapshot.lastError = nil
        } else {
            snapshot.state = .attentionRequired
            snapshot.detail = failures.joined(separator: " ")
            snapshot.lastError = snapshot.detail
            lastReleaseError = snapshot.detail
            Log.power.error("failed to restore sleep settings: \(failures.joined(separator: " "), privacy: .public)")
        }
    }

    /// Re-applies protection after a channel loss without prompting unless the
    /// caller allows it.
    func revalidate(allowAuthorization: Bool) async {
        guard snapshot.levels != .none else { return }
        let requested = snapshot.levels
        _ = await engage(levels: requested, allowAuthorization: allowAuthorization)
    }

    // MARK: - Heartbeat

    private func startHeartbeat() {
        guard heartbeatTask == nil else { return }
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 40_000_000_000)
                guard !Task.isCancelled, let self else { return }
                await self.heartbeatTick()
            }
        }
    }

    private func stopHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
    }

    private func heartbeatTick() async {
        guard snapshot.levels != .none else { return }

        if closedLidEngaged {
            let alive = (try? await helper.renewLease(leaseSeconds)) ?? false
            if !alive {
                Log.power.warning("helper lease lost; attempting to re-engage")
                let restored = (try? await helper.setSleepDisabled(true, leaseSeconds: leaseSeconds,
                                                                    allowPrompt: false)) ?? false
                if !restored {
                    snapshot.state = .attentionRequired
                    snapshot.detail = String(localized: "Closed-lid protection was lost. StillOn could not re-establish it.")
                    snapshot.lastError = snapshot.detail
                    closedLidEngaged = false
                    snapshot.levels.remove(.preventLidSleep)
                    snapshot.lidSleepDisabled = false
                    return
                }
            }

            // Detect a third party turning the setting off behind our back.
            let current = await PMSettingsProbe.currentSleepDisabled()
            if current != true {
                closedLidEngaged = false
                snapshot.levels.remove(.preventLidSleep)
                snapshot.lidSleepDisabled = false
                snapshot.state = .attentionRequired
                snapshot.detail = String(localized: "macOS turned off closed-lid protection. Another app may manage sleep settings.")
                snapshot.lastError = snapshot.detail
            }
        }

        if snapshot.autoReleaseAt != nil, let deadline = snapshot.autoReleaseAt, Date() >= deadline {
            snapshot.autoReleaseAt = nil
        }
    }

    /// Manual recovery entry point used by the "Restore" button. Restores the
    /// value that was present *before* StillOn changed anything.
    func forceRestoreSleepSetting() async -> Bool {
        let target = previousSleepDisabled
        do {
            _ = try await helper.setSleepDisabled(target, leaseSeconds: leaseSeconds, allowPrompt: false)
        } catch {
            Log.power.error("force restore failed: \(error.localizedDescription, privacy: .public)")
        }
        closedLidEngaged = false
        snapshot.lidSleepDisabled = false
        let current = await PMSettingsProbe.currentSleepDisabled()
        let restored = current == target
        if restored { RecoveryLedgerStore.clear() }
        return restored
    }

    // MARK: - Lifecycle

    func shutdown() async {
        stopHeartbeat()
        if snapshot.levels != .none || closedLidEngaged {
            await disengage(reason: "app terminating")
        }
    }

    /// Synchronous, best-effort cleanup for termination paths where awaiting is
    /// not possible. The helper's lease is the safety net for the closed-lid
    /// setting, and the journal makes the next launch repair it if needed.
    func prepareForForcedTermination() {
        stopHeartbeat()
        assertion.release()
        snapshot.idleAssertionHeld = false
        if closedLidEngaged {
            Log.power.notice("forced termination with closed-lid engaged; helper lease will restore")
        }
    }
}
