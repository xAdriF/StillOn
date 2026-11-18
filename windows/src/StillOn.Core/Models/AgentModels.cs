namespace StillOn.Core.Models;

public enum AgentState
{
    NotDetected,
    Idle,
    Running,
    Unknown
}

public enum AgentEvidence
{
    None,
    Process,
    Hook
}

public enum AgentConfidence
{
    None,
    Estimated,
    Verified
}

public enum HookSignal
{
    None,
    Running,
    Finished
}

public sealed record HookState(HookSignal Signal, DateTimeOffset Timestamp, string? Session)
{
    public static readonly HookState None = new(HookSignal.None, DateTimeOffset.MinValue, null);
}

public sealed record AgentDescriptor(
    string Id,
    string DisplayName,
    string ShortName,
    string Accent,
    IReadOnlyList<string> Executables,
    IReadOnlyList<string> CommandLineMarkers,
    bool SupportsHooks,
    string DetectionQuality);

public sealed record ProcessSample(
    int ProcessId,
    string Name,
    string CommandLine,
    DateTimeOffset StartedAt,
    double CpuPercent);

public sealed record AgentSnapshot(
    AgentDescriptor Descriptor,
    AgentState State,
    AgentEvidence Evidence,
    AgentConfidence Confidence,
    int? ProcessId,
    double? CpuPercent,
    DateTimeOffset? Since,
    string? Detail);

public sealed record CustomAgent(string Name, string ExecutableName);
