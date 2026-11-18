import Foundation

/// A hook-derived signal for one provider, reduced to what the resolver needs.
struct HookSignal: Equatable, Sendable {
    var state: AgentState
    var eventName: String
    var age: TimeInterval
    var startedAt: Date?
    var sessionCount: Int
}

/// Inputs to the state resolver.
struct AgentActivityInput: Equatable, Sendable {
    var enabled: Bool = true
    var installed: Bool = false
    var hooksInstalled: Bool = false
    var hasProcess: Bool = false
    var processCount: Int = 0
    var cpuPercent: Double = 0
    var processAge: TimeInterval = 0
    var hook: HookSignal?
}

struct AgentActivityResolution: Equatable, Sendable {
    var state: AgentState
    var evidence: ActivityEvidence
    var confidence: ActivityConfidence
    var detail: String
}

/// Deterministic state machine that turns raw signals into an agent state.
///
/// Design rules:
/// * Hook events are authoritative and are the only source of `finished`.
/// * CPU activity is a heuristic and is always reported as `.estimated`.
/// * A visible process with no activity is `idle`, never `running`.
/// * Nothing is reported as `running` without a signal.
enum AgentActivityResolver {
    /// A hook "running" signal older than this is considered stale when the
    /// process is gone. Prevents an agent that was killed without `SessionEnd`
    /// from keeping a closed Mac awake for half an hour.
    static let staleHookInterval: TimeInterval = 3 * 60
    /// A running hook is trusted while the process is alive for longer than this.
    static let hookTrustInterval: TimeInterval = 30 * 60
    /// CPU percentage above which a process without hook evidence is considered
    /// busy. Deliberately conservative: node-based agents can idle at 3–6 %, and
    /// a false positive would keep a closed Mac awake indefinitely.
    static let cpuBusyThreshold: Double = 8.0
    static let processGraceInterval: TimeInterval = 8

    static func resolve(_ input: AgentActivityInput) -> AgentActivityResolution {
        guard input.enabled else {
            return .init(state: .notDetected, evidence: .none, confidence: .none,
                         detail: String(localized: "Integration disabled"))
        }
        guard input.installed else {
            return .init(state: .notDetected, evidence: .none, confidence: .none,
                         detail: String(localized: "Not installed"))
        }

        if let hook = input.hook {
            let isStale = hook.state == .running
                && hook.age > staleHookInterval
                && !input.hasProcess
            if !isStale {
                let detail: String
                switch hook.state {
                case .running:
                    detail = String(localized: "Hook · \(hook.eventName)")
                case .waitingForInput:
                    detail = String(localized: "Hook · \(hook.eventName)")
                case .finished:
                    detail = String(localized: "Session ended")
                default:
                    detail = hook.eventName
                }
                if hook.state == .running || hook.state == .waitingForInput || hook.state == .finished {
                    return .init(state: hook.state, evidence: .hook, confidence: .verified, detail: detail)
                }
            }
        }

        if input.hasProcess {
            if input.cpuPercent >= cpuBusyThreshold {
                let bucket = max(5, Int((input.cpuPercent / 5).rounded()) * 5)
                return .init(state: .running, evidence: .processActivity, confidence: .estimated,
                             detail: String(localized: "CPU \(bucket)%"))
            }
            if input.processAge < processGraceInterval {
                return .init(state: .unknown, evidence: .processActivity, confidence: .estimated,
                             detail: String(localized: "Process started just now"))
            }
            return .init(state: .idle, evidence: .processActivity, confidence: .estimated,
                         detail: String(localized: "Process open · no activity"))
        }

        // No process, no fresh hook signal.
        if input.hook?.state == .finished {
            return .init(state: .finished, evidence: .hook, confidence: .verified, detail: "Session ended")
        }
        return .init(state: .notRunning, evidence: .none, confidence: .none, detail: String(localized: "Ready when you are"))
    }
}
