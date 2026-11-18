import Foundation

// MARK: - Agent state

/// The observable state of a single AI agent integration.
///
/// StillOn never fabricates a "running" state. Each state is paired with the
/// evidence that produced it, so the UI can say *why* it believes an agent is busy.
enum AgentState: String, Codable, Sendable, CaseIterable {
    case running
    case waitingForInput
    case idle
    case finished
    case unknown
    case notRunning
    case notDetected

    var title: String {
        switch self {
        case .running: String(localized: "Running")
        case .waitingForInput: String(localized: "Waiting for Input")
        case .idle: String(localized: "Idle")
        case .finished: String(localized: "Finished")
        case .unknown: String(localized: "Unknown")
        case .notRunning: String(localized: "Not running")
        case .notDetected: String(localized: "Not detected")
        }
    }

    var isBusy: Bool { self == .running }

    /// Whether a task in this state should keep the Mac awake.
    var requiresProtection: Bool { self == .running }
}

/// How StillOn learned the state. Surfaced in the UI and in diagnostics so the
/// difference between a hook event and a CPU heuristic is never hidden.
enum ActivityEvidence: String, Codable, Sendable {
    case hook
    case processActivity
    case installed
    case none

    var label: String {
        switch self {
        case .hook: String(localized: "Hook event")
        case .processActivity: String(localized: "Process activity")
        case .installed: String(localized: "Installed")
        case .none: String(localized: "No signal")
        }
    }

    var isAuthoritative: Bool { self == .hook }
}

/// Confidence is deliberately binary: authoritative or estimated.
enum ActivityConfidence: String, Codable, Sendable {
    case verified
    case estimated
    case none
}

// MARK: - Provider identity

enum AgentProviderID: Hashable, Codable, Sendable {
    case claudeCode
    case codex
    case gemini
    case opencode
    case githubCopilot
    case cursor
    case aider
    case qwen
    case amazonQ
    case goose
    case amp
    case crush
    case droid
    case custom(String)

    var key: String {
        switch self {
        case .claudeCode: "claude"
        case .codex: "codex"
        case .gemini: "gemini"
        case .opencode: "opencode"
        case .githubCopilot: "copilot"
        case .cursor: "cursor"
        case .aider: "aider"
        case .qwen: "qwen"
        case .amazonQ: "amazonq"
        case .goose: "goose"
        case .amp: "amp"
        case .crush: "crush"
        case .droid: "droid"
        case .custom(let name): "custom:\(name)"
        }
    }

    var isBuiltin: Bool {
        if case .custom = self { return false }
        return true
    }

    init?(key: String) {
        switch key {
        case "claude": self = .claudeCode
        case "codex": self = .codex
        case "gemini": self = .gemini
        case "opencode": self = .opencode
        case "copilot": self = .githubCopilot
        case "cursor": self = .cursor
        case "aider": self = .aider
        case "qwen": self = .qwen
        case "amazonq": self = .amazonQ
        case "goose": self = .goose
        case "amp": self = .amp
        case "crush": self = .crush
        case "droid": self = .droid
        default:
            guard key.hasPrefix("custom:"), key.count > 7 else { return nil }
            self = .custom(String(key.dropFirst(7)))
        }
    }
}

// MARK: - Session

/// One detected agent, possibly with several concurrent sessions.
struct AgentSession: Identifiable, Equatable, Sendable {
    let id: UUID
    let providerID: AgentProviderID
    var state: AgentState
    var evidence: ActivityEvidence
    var confidence: ActivityConfidence
    var startedAt: Date?
    var lastSignalAt: Date?
    var activity: Double
    var detail: String
    var pid: Int32?

    init(id: UUID = UUID(),
         providerID: AgentProviderID,
         state: AgentState,
         evidence: ActivityEvidence = .none,
         confidence: ActivityConfidence = .none,
         startedAt: Date? = nil,
         lastSignalAt: Date? = nil,
         activity: Double = 0,
         detail: String = "",
         pid: Int32? = nil) {
        self.id = id
        self.providerID = providerID
        self.state = state
        self.evidence = evidence
        self.confidence = confidence
        self.startedAt = startedAt
        self.lastSignalAt = lastSignalAt
        self.activity = activity
        self.detail = detail
        self.pid = pid
    }

    var duration: TimeInterval {
        guard let startedAt else { return 0 }
        return Date().timeIntervalSince(startedAt)
    }
}

/// Aggregate of all sessions per provider, used by the popover list.
struct AgentSummary: Identifiable, Equatable, Sendable {
    var id: AgentProviderID { descriptor.id }

    /// `activity` changes on every scan and is not displayed anywhere, so it is
    /// deliberately excluded: equality drives whether the UI re-renders.
    static func == (lhs: AgentSummary, rhs: AgentSummary) -> Bool {
        lhs.descriptor == rhs.descriptor
            && lhs.state == rhs.state
            && lhs.evidence == rhs.evidence
            && lhs.confidence == rhs.confidence
            && lhs.sessions == rhs.sessions
            && lhs.startedAt == rhs.startedAt
            && lhs.detail == rhs.detail
            && lhs.isEnabled == rhs.isEnabled
            && lhs.installed == rhs.installed
            && lhs.hookInstalled == rhs.hookInstalled
    }
    let descriptor: AgentProviderDescriptor
    var state: AgentState
    var evidence: ActivityEvidence
    var confidence: ActivityConfidence
    var sessions: Int
    var startedAt: Date?
    var activity: Double
    var detail: String
    var isEnabled: Bool
    var installed: Bool
    var hookInstalled: Bool

    var duration: TimeInterval {
        guard let startedAt, state.requiresProtection else { return 0 }
        return Date().timeIntervalSince(startedAt)
    }

    var isProtected: Bool { state.requiresProtection && isEnabled }
}
