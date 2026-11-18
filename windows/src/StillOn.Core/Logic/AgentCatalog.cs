using StillOn.Core.Models;

namespace StillOn.Core.Logic;

/// <summary>
/// Declarative agent integrations. Detection is data only: executable names and
/// command-line markers. Adding a provider never changes the monitor.
/// </summary>
public static class AgentCatalog
{
    public static readonly AgentDescriptor ClaudeCode = new(
        "claude",
        "Claude Code",
        "Claude",
        "#D97757",
        ["claude"],
        ["claude-code", ".claude/local", "@anthropic-ai/claude", "/claude/cli.js", "claude.exe"],
        true,
        "hook");

    public static readonly AgentDescriptor Codex = new(
        "codex",
        "Codex CLI",
        "Codex",
        "#10A37F",
        ["codex"],
        ["/codex", "codex-cli", "@openai/codex", "codex.exe"],
        true,
        "mixed");

    public static readonly AgentDescriptor Gemini = new(
        "gemini",
        "Gemini CLI",
        "Gemini",
        "#4285F4",
        ["gemini"],
        ["gemini-cli", "@google/gemini", "gemini.exe"],
        false,
        "process");

    public static readonly AgentDescriptor OpenCode = new(
        "opencode",
        "OpenCode",
        "OpenCode",
        "#8B5CF6",
        ["opencode"],
        ["opencode-ai", "/opencode", "opencode.exe"],
        true,
        "hook");

    public static readonly AgentDescriptor GitHubCopilot = new(
        "copilot",
        "GitHub Copilot CLI",
        "Copilot",
        "#6E7681",
        ["copilot"],
        ["@github/copilot", "gh copilot", "copilot-cli", "copilot.exe"],
        false,
        "process");

    public static readonly AgentDescriptor Cursor = new(
        "cursor",
        "Cursor CLI",
        "Cursor",
        "#5B6CFF",
        ["cursor-agent", "cursor"],
        ["cursor-agent", "cursor-cli", "cursor.exe"],
        false,
        "process");

    public static readonly AgentDescriptor Aider = new(
        "aider",
        "Aider",
        "Aider",
        "#D6A84F",
        ["aider"],
        ["aider-chat", "aider/main", "aider.exe"],
        false,
        "process");

    public static readonly AgentDescriptor Qwen = new(
        "qwen",
        "Qwen Code",
        "Qwen",
        "#7C5CFF",
        ["qwen"],
        ["qwen-code", "@qwen", "qwen.exe"],
        false,
        "process");

    public static readonly AgentDescriptor AmazonQ = new(
        "amazon-q",
        "Amazon Q Developer",
        "Amazon Q",
        "#FF9900",
        ["amazon-q"],
        ["amazon-q", "q-developer", "q chat", "amazon-q.exe"],
        false,
        "process");

    public static readonly AgentDescriptor Goose = new(
        "goose",
        "Goose",
        "Goose",
        "#4CAF50",
        ["goose"],
        ["block/goose", "goose-cli", "goose.exe"],
        false,
        "process");

    public static readonly AgentDescriptor Amp = new(
        "amp",
        "Amp",
        "Amp",
        "#E5484D",
        ["amp"],
        ["@sourcegraph/amp", "amp-cli", "amp.exe"],
        false,
        "process");

    public static readonly AgentDescriptor Crush = new(
        "crush",
        "Crush",
        "Crush",
        "#F06292",
        ["crush"],
        ["charmbracelet/crush", "crush-cli", "crush.exe"],
        false,
        "process");

    public static readonly AgentDescriptor Droid = new(
        "droid",
        "Factory Droid",
        "Droid",
        "#26A69A",
        ["droid"],
        ["factory-ai", "factory/droid", "droid-cli", "droid.exe"],
        false,
        "process");

    public static readonly IReadOnlyList<AgentDescriptor> Builtins =
    [
        ClaudeCode, Codex, Gemini, OpenCode, GitHubCopilot,
        Cursor, Aider, Qwen, AmazonQ, Goose, Amp, Crush, Droid
    ];

    public static IReadOnlyList<AgentDescriptor> All(IEnumerable<CustomAgent>? custom = null)
    {
        var result = new List<AgentDescriptor>(Builtins);
        if (custom is null) return result;

        foreach (var agent in custom)
        {
            if (string.IsNullOrWhiteSpace(agent.Name) || string.IsNullOrWhiteSpace(agent.ExecutableName))
                continue;
            result.Add(new AgentDescriptor(
                $"custom:{agent.Name}",
                agent.Name.Trim(),
                agent.Name.Trim(),
                "#4CAF50",
                [agent.ExecutableName.Trim()],
                [],
                false,
                "custom"));
        }
        return result;
    }

    public static AgentDescriptor? Find(string id, IEnumerable<CustomAgent>? custom = null) =>
        All(custom).FirstOrDefault(agent => agent.Id == id);
}
