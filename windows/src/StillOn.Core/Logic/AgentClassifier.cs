using StillOn.Core.Models;

namespace StillOn.Core.Logic;

/// <summary>
/// Pure state machine that turns process samples and hook signals into one
/// displayed state. Kept free of platform APIs so it can be unit tested.
/// </summary>
public static class AgentClassifier
{
    public const double BusyCpuPercent = 8.0;
    public static readonly TimeSpan HookFreshness = TimeSpan.FromMinutes(3);

    public static AgentSnapshot Classify(
        AgentDescriptor descriptor,
        IReadOnlyList<ProcessSample> processes,
        HookState? hook,
        DateTimeOffset now)
    {
        var matches = processes
            .Where(process => Matches(descriptor, process))
            .OrderByDescending(process => process.CpuPercent)
            .ToList();

        var best = matches.FirstOrDefault();
        var hookFresh = hook is not null
                        && hook.Signal != HookSignal.None
                        && now - hook.Timestamp <= HookFreshness
                        && now >= hook.Timestamp;

        if (hookFresh && hook!.Signal == HookSignal.Running)
        {
            return new AgentSnapshot(
                descriptor,
                AgentState.Running,
                AgentEvidence.Hook,
                AgentConfidence.Verified,
                best?.ProcessId,
                best?.CpuPercent,
                best?.StartedAt ?? hook.Timestamp,
                "hook");
        }

        if (best is not null)
        {
            var running = best.CpuPercent >= BusyCpuPercent;
            return new AgentSnapshot(
                descriptor,
                running ? AgentState.Running : AgentState.Idle,
                AgentEvidence.Process,
                AgentConfidence.Estimated,
                best.ProcessId,
                best.CpuPercent,
                best.StartedAt,
                running ? "cpu" : "low-cpu");
        }

        if (hookFresh && hook!.Signal == HookSignal.Finished)
        {
            return new AgentSnapshot(
                descriptor,
                AgentState.Idle,
                AgentEvidence.Hook,
                AgentConfidence.Verified,
                null,
                null,
                null,
                "finished");
        }

        return new AgentSnapshot(
            descriptor,
            AgentState.NotDetected,
            AgentEvidence.None,
            AgentConfidence.None,
            null,
            null,
            null,
            null);
    }

    public static bool Matches(AgentDescriptor descriptor, ProcessSample process)
    {
        var name = NormalizeExecutable(process.Name);
        if (name.Length > 0 && descriptor.Executables.Any(executable =>
                string.Equals(NormalizeExecutable(executable), name, StringComparison.OrdinalIgnoreCase)))
        {
            return true;
        }

        var commandLine = process.CommandLine;
        return commandLine.Length > 0 && descriptor.CommandLineMarkers.Any(marker =>
            marker.Length > 0 && commandLine.Contains(marker, StringComparison.OrdinalIgnoreCase));
    }

    private static string NormalizeExecutable(string value)
    {
        if (string.IsNullOrWhiteSpace(value)) return string.Empty;
        var name = value.Trim().Trim('"');
        var slash = name.LastIndexOfAny(['\\', '/']);
        if (slash >= 0) name = name[(slash + 1)..];
        if (name.EndsWith(".exe", StringComparison.OrdinalIgnoreCase))
            name = name[..^4];
        return name;
    }
}
