import Foundation

/// Decides when protection may end because the agents it was keeping awake
/// have stopped working. Opt-in: see `SettingsStore.stopWhenAgentsFinish`.
///
/// Rules:
/// * Nothing happens until an agent has been seen working during this
///   protection session, so turning protection on before starting an agent
///   never switches it straight off again.
/// * Once armed, every agent must stay quiet for the whole grace period. Any
///   new activity cancels the countdown.
struct AgentFinishWatcher: Equatable, Sendable {
    private(set) var sawBusyAgent = false
    private(set) var quietSince: Date?

    /// When protection will end if nothing starts working again.
    func deadline(grace: TimeInterval) -> Date? {
        quietSince.map { $0.addingTimeInterval(grace) }
    }

    mutating func reset() {
        sawBusyAgent = false
        quietSince = nil
    }

    /// Feeds one observation. Returns true when the grace period has fully
    /// elapsed and protection should end.
    mutating func update(busy: Bool, now: Date, grace: TimeInterval) -> Bool {
        if busy {
            sawBusyAgent = true
            quietSince = nil
            return false
        }
        guard sawBusyAgent else { return false }
        let since = quietSince ?? now
        quietSince = since
        return now.timeIntervalSince(since) >= grace
    }
}
