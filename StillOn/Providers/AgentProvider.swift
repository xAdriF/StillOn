import Foundation

/// Declarative description of an agent integration.
///
/// Detection is expressed as data (executable names + argv markers) so that new
/// providers — and user-defined custom agents — never require changes to the
/// monitor or the rest of the core.
struct AgentProviderDescriptor: Identifiable, Equatable, Sendable {
    let id: AgentProviderID
    let displayName: String
    let shortName: String
    let symbolName: String
    /// Basenames of the process executable (`claude`, `codex`, …).
    let executableNames: Set<String>
    /// Substrings matched against argv, for agents launched through a runtime
    /// (e.g. Claude Code runs as `node …/@anthropic-ai/claude-code/cli.js`).
    let argvMarkers: [String]
    let supportsHooks: Bool
    let hookEvents: [String]
    let hookInstallerKind: HookInstallerKind
    /// Honest description of how precise the integration is.
    let detectionQuality: String

    enum HookInstallerKind: String, Sendable {
        case claudeSettings
        case codexConfig
        case opencodePlugin
        case none
    }

    var key: String { id.key }
}

enum ProviderRegistry {
    static let claudeCode = AgentProviderDescriptor(
        id: .claudeCode,
        displayName: "Claude Code",
        shortName: "Claude",
        symbolName: "sparkle",
        executableNames: ["claude"],
        argvMarkers: ["claude-code", ".claude/local", "@anthropic-ai/claude", "/claude/cli.js"],
        supportsHooks: true,
        hookEvents: ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse",
                     "Notification", "Stop", "SubagentStop", "SessionEnd", "PreCompact"],
        hookInstallerKind: .claudeSettings,
        detectionQuality: String(localized: "Hook-based: exact start and end of every task.")
    )

    static let codex = AgentProviderDescriptor(
        id: .codex,
        displayName: "Codex CLI",
        shortName: "Codex",
        symbolName: "chevron.left.forwardslash.chevron.right",
        executableNames: ["codex"],
        argvMarkers: ["bin/codex", "@openai/codex"],
        supportsHooks: true,
        hookEvents: ["agent-turn-complete"],
        hookInstallerKind: .codexConfig,
        detectionQuality: String(localized: "Notify hook where configured, process activity otherwise.")
    )

    static let gemini = AgentProviderDescriptor(
        id: .gemini,
        displayName: "Gemini CLI",
        shortName: "Gemini",
        symbolName: "diamond",
        executableNames: ["gemini"],
        argvMarkers: ["gemini-cli", "@google/gemini"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let opencode = AgentProviderDescriptor(
        id: .opencode,
        displayName: "OpenCode",
        shortName: "OpenCode",
        symbolName: "terminal",
        executableNames: ["opencode"],
        argvMarkers: ["opencode-ai", "/opencode"],
        supportsHooks: true,
        hookEvents: ["UserPromptSubmit", "Stop"],
        hookInstallerKind: .opencodePlugin,
        detectionQuality: String(localized: "Plugin-based: exact start and end of every turn.")
    )

    static let githubCopilot = AgentProviderDescriptor(
        id: .githubCopilot,
        displayName: "GitHub Copilot CLI",
        shortName: "Copilot",
        symbolName: "chevron.left.forwardslash.chevron.right",
        executableNames: ["copilot"],
        argvMarkers: ["@github/copilot", "gh copilot", "copilot-cli"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let cursor = AgentProviderDescriptor(
        id: .cursor,
        displayName: "Cursor CLI",
        shortName: "Cursor",
        symbolName: "cursorarrow.rays",
        executableNames: ["cursor-agent", "cursor"],
        argvMarkers: ["cursor-agent", "cursor-cli"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let aider = AgentProviderDescriptor(
        id: .aider,
        displayName: "Aider",
        shortName: "Aider",
        symbolName: "pencil.and.outline",
        executableNames: ["aider"],
        argvMarkers: ["aider-chat", "aider/main"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let qwen = AgentProviderDescriptor(
        id: .qwen,
        displayName: "Qwen Code",
        shortName: "Qwen",
        symbolName: "sparkles",
        executableNames: ["qwen"],
        argvMarkers: ["qwen-code", "@qwen"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let amazonQ = AgentProviderDescriptor(
        id: .amazonQ,
        displayName: "Amazon Q Developer",
        shortName: "Amazon Q",
        symbolName: "cloud",
        executableNames: ["amazon-q"],
        argvMarkers: ["amazon-q", "q-developer", "q chat"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let goose = AgentProviderDescriptor(
        id: .goose,
        displayName: "Goose",
        shortName: "Goose",
        symbolName: "bird",
        executableNames: ["goose"],
        argvMarkers: ["block/goose", "goose-cli"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let amp = AgentProviderDescriptor(
        id: .amp,
        displayName: "Amp",
        shortName: "Amp",
        symbolName: "bolt",
        executableNames: ["amp"],
        argvMarkers: ["@sourcegraph/amp", "amp-cli"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let crush = AgentProviderDescriptor(
        id: .crush,
        displayName: "Crush",
        shortName: "Crush",
        symbolName: "heart",
        executableNames: ["crush"],
        argvMarkers: ["charmbracelet/crush", "crush-cli"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let droid = AgentProviderDescriptor(
        id: .droid,
        displayName: "Factory Droid",
        shortName: "Droid",
        symbolName: "cpu",
        executableNames: ["droid"],
        argvMarkers: ["factory-ai", "factory/droid", "droid-cli"],
        supportsHooks: false,
        hookEvents: [],
        hookInstallerKind: .none,
        detectionQuality: String(localized: "Process activity only. Task boundaries are estimated.")
    )

    static let builtins: [AgentProviderDescriptor] = [
        claudeCode, codex, gemini, opencode,
        githubCopilot, cursor, aider, qwen, amazonQ, goose, amp, crush, droid
    ]

    static func descriptor(for id: AgentProviderID, custom: [CustomAgentDefinition]) -> AgentProviderDescriptor? {
        if let builtin = builtins.first(where: { $0.id == id }) { return builtin }
        guard case .custom(let name) = id,
              let definition = custom.first(where: { $0.name == name }) else { return nil }
        return AgentProviderDescriptor(
            id: id,
            displayName: name,
            shortName: name,
            symbolName: "cpu",
            executableNames: [definition.executableName],
            argvMarkers: [],
            supportsHooks: false,
            hookEvents: [],
            hookInstallerKind: .none,
            detectionQuality: String(localized: "Custom process match. Task boundaries are estimated.")
        )
    }

    static func all(custom: [CustomAgentDefinition]) -> [AgentProviderDescriptor] {
        builtins + custom.map { definition in
            AgentProviderDescriptor(
                id: .custom(definition.name),
                displayName: definition.name,
                shortName: definition.name,
                symbolName: "cpu",
                executableNames: [definition.executableName],
                argvMarkers: [],
                supportsHooks: false,
                hookEvents: [],
                hookInstallerKind: .none,
                detectionQuality: String(localized: "Custom process match. Task boundaries are estimated.")
            )
        }
    }
}

/// A user-defined CLI agent, matched by executable name.
struct CustomAgentDefinition: Codable, Equatable, Sendable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var executableName: String
}
