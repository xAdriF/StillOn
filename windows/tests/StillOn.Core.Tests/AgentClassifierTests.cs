using StillOn.Core.Logic;
using StillOn.Core.Models;
using Xunit;

namespace StillOn.Core.Tests;

public sealed class AgentClassifierTests
{
    private static readonly DateTimeOffset Now = new(2026, 11, 18, 10, 0, 0, TimeSpan.Zero);

    private static ProcessSample Process(
        string name = "claude.exe",
        string commandLine = "claude",
        double cpu = 25,
        int pid = 42,
        int minutesAgo = 5) =>
        new(pid, name, commandLine, Now.AddMinutes(-minutesAgo), cpu);

    [Fact]
    public void BusyProcessIsRunning()
    {
        var snapshot = AgentClassifier.Classify(
            AgentCatalog.ClaudeCode, [Process()], HookState.None, Now);

        Assert.Equal(AgentState.Running, snapshot.State);
        Assert.Equal(AgentEvidence.Process, snapshot.Evidence);
        Assert.Equal(AgentConfidence.Estimated, snapshot.Confidence);
        Assert.Equal(42, snapshot.ProcessId);
    }

    [Fact]
    public void IdleProcessIsNotShownAsRunning()
    {
        var snapshot = AgentClassifier.Classify(
            AgentCatalog.ClaudeCode, [Process(cpu: 2)], HookState.None, Now);

        Assert.Equal(AgentState.Idle, snapshot.State);
    }

    [Fact]
    public void MissingProcessIsNotDetected()
    {
        var snapshot = AgentClassifier.Classify(
            AgentCatalog.ClaudeCode, [Process(name: "codex.exe", commandLine: "codex")], HookState.None, Now);

        Assert.Equal(AgentState.NotDetected, snapshot.State);
    }

    [Fact]
    public void CommandLineMarkerMatchesNodeRuntime()
    {
        var sample = Process(
            name: "node.exe",
            commandLine: @"node C:\Users\me\AppData\Roaming\npm\node_modules\@anthropic-ai\claude-code\cli.js",
            cpu: 30);

        var snapshot = AgentClassifier.Classify(AgentCatalog.ClaudeCode, [sample], HookState.None, Now);

        Assert.Equal(AgentState.Running, snapshot.State);
    }

    [Fact]
    public void FreshRunningHookWinsWithoutAProcess()
    {
        var hook = new HookState(HookSignal.Running, Now.AddSeconds(-5), "session-1");
        var snapshot = AgentClassifier.Classify(AgentCatalog.ClaudeCode, [], hook, Now);

        Assert.Equal(AgentState.Running, snapshot.State);
        Assert.Equal(AgentEvidence.Hook, snapshot.Evidence);
        Assert.Equal(AgentConfidence.Verified, snapshot.Confidence);
    }

    [Fact]
    public void StaleRunningHookDoesNotKeepAgentRunning()
    {
        var hook = new HookState(HookSignal.Running, Now.AddMinutes(-5), "session-1");
        var snapshot = AgentClassifier.Classify(AgentCatalog.ClaudeCode, [], hook, Now);

        Assert.Equal(AgentState.NotDetected, snapshot.State);
    }

    [Fact]
    public void FinishedHookIsIdle()
    {
        var hook = new HookState(HookSignal.Finished, Now.AddSeconds(-3), "session-1");
        var snapshot = AgentClassifier.Classify(AgentCatalog.ClaudeCode, [], hook, Now);

        Assert.Equal(AgentState.Idle, snapshot.State);
        Assert.Equal(AgentEvidence.Hook, snapshot.Evidence);
    }

    [Fact]
    public void HighestCpuProcessIsDisplayed()
    {
        var slow = Process(cpu: 4, pid: 1);
        var fast = Process(cpu: 40, pid: 2);
        var snapshot = AgentClassifier.Classify(AgentCatalog.ClaudeCode, [slow, fast], HookState.None, Now);

        Assert.Equal(2, snapshot.ProcessId);
        Assert.Equal(40, snapshot.CpuPercent);
    }

    [Fact]
    public void ExecutableMatchingIsCaseInsensitive()
    {
        var sample = Process(name: "CLAUDE.EXE", commandLine: "CLAUDE.EXE");
        var snapshot = AgentClassifier.Classify(AgentCatalog.ClaudeCode, [sample], HookState.None, Now);

        Assert.Equal(AgentState.Running, snapshot.State);
    }

    [Fact]
    public void CustomAgentUsesItsExecutable()
    {
        var custom = AgentCatalog.All([new CustomAgent("My Agent", "my-agent.exe")])
            .First(agent => agent.Id.StartsWith("custom:", StringComparison.Ordinal));

        var snapshot = AgentClassifier.Classify(
            custom, [Process(name: "my-agent.exe", commandLine: "my-agent.exe")], HookState.None, Now);

        Assert.Equal(AgentState.Running, snapshot.State);
    }

    [Fact]
    public void CatalogContainsThirteenBuiltins()
    {
        Assert.Equal(13, AgentCatalog.Builtins.Count);
    }
}
