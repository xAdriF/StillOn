using StillOn.Core.Logic;
using StillOn.Core.Models;

namespace StillOn.Infrastructure;

/// <summary>
/// Scans only while a StillOn surface is visible. With the popover closed the
/// app has no process polling and no UI wake-ups.
/// </summary>
public sealed class AgentMonitor
{
    private readonly SettingsStore _settings;
    private readonly ProcessScanner _scanner = new();
    private readonly HookStore _hooks = new();
    private readonly object _gate = new();
    private CancellationTokenSource? _scan;
    private IReadOnlyList<AgentSnapshot> _snapshots = [];
    private bool _foreground;

    public AgentMonitor(SettingsStore settings)
    {
        _settings = settings;
        _hooks.Purge(TimeSpan.FromHours(3));
    }

    public event EventHandler? Updated;

    public IReadOnlyList<AgentSnapshot> Snapshots
    {
        get { lock (_gate) return _snapshots; }
    }

    public int RunningCount => Snapshots.Count(snapshot => snapshot.State == AgentState.Running);

    public void SetForeground(bool foreground)
    {
        if (foreground == _foreground) return;
        _foreground = foreground;
        if (foreground)
        {
            _scan?.Cancel();
            _scan = new CancellationTokenSource();
            _ = Task.Run(() => ScanLoopAsync(_scan.Token));
        }
        else
        {
            _scan?.Cancel();
            _scan = null;
        }
    }

    public Task ScanOnceAsync() => Task.Run(() =>
    {
        var samples = _scanner.Scan();
        var now = DateTimeOffset.UtcNow;
        var settings = _settings.Current;
        var disabled = settings.DisabledAgents.ToHashSet(StringComparer.OrdinalIgnoreCase);

        var snapshots = AgentCatalog.All(settings.CustomAgents)
            .Where(descriptor => !disabled.Contains(descriptor.Id))
            .Select(descriptor => AgentClassifier.Classify(
                descriptor, samples, _hooks.Latest(descriptor.Id), now))
            .OrderBy(snapshot => SortOrder(snapshot.State))
            .ThenByDescending(snapshot => snapshot.CpuPercent ?? 0)
            .ThenBy(snapshot => snapshot.Descriptor.DisplayName, StringComparer.CurrentCultureIgnoreCase)
            .ToList();

        lock (_gate) _snapshots = snapshots;
        Updated?.Invoke(this, EventArgs.Empty);
    });

    public void SetEnabled(string agentId, bool enabled)
    {
        _settings.Update(settings =>
        {
            var disabled = settings.DisabledAgents.ToHashSet(StringComparer.OrdinalIgnoreCase);
            if (enabled) disabled.Remove(agentId);
            else disabled.Add(agentId);
            settings.DisabledAgents = [.. disabled];
        });
        _ = ScanOnceAsync();
    }

    private async Task ScanLoopAsync(CancellationToken cancellationToken)
    {
        while (!cancellationToken.IsCancellationRequested)
        {
            await ScanOnceAsync();
            try
            {
                await Task.Delay(TimeSpan.FromSeconds(2.5), cancellationToken);
            }
            catch (OperationCanceledException)
            {
                return;
            }
        }
    }

    private static int SortOrder(AgentState state) => state switch
    {
        AgentState.Running => 0,
        AgentState.Idle => 1,
        AgentState.Unknown => 2,
        _ => 3
    };
}
