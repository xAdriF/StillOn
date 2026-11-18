using Avalonia.Media;
using CommunityToolkit.Mvvm.ComponentModel;
using StillOn.Core.Logic;
using StillOn.Core.Models;
using StillOn.Infrastructure;

namespace StillOn.ViewModels;

public sealed partial class AgentRowViewModel : ObservableObject
{
    public AgentRowViewModel(AgentSnapshot snapshot, LocalizationService loc, DateTimeOffset now)
    {
        Descriptor = snapshot.Descriptor;
        Update(snapshot, loc, now);
        Accent = Brush.Parse(snapshot.Descriptor.Accent);
        Initials = BuildInitials(snapshot.Descriptor.ShortName);
    }

    public AgentDescriptor Descriptor { get; }
    public IBrush Accent { get; }
    public string Initials { get; }
    public string Name => Descriptor.DisplayName;
    public string ShortName => Descriptor.ShortName;

    [ObservableProperty] private bool _isRunning;
    [ObservableProperty] private string _stateText = string.Empty;
    [ObservableProperty] private string _detailText = string.Empty;
    [ObservableProperty] private string _durationText = string.Empty;
    [ObservableProperty] private string _badgeText = string.Empty;
    [ObservableProperty] private string _cpuText = string.Empty;

    private DateTimeOffset? _since;

    public void Update(AgentSnapshot snapshot, LocalizationService loc, DateTimeOffset now)
    {
        _since = snapshot.Since;
        IsRunning = snapshot.State == AgentState.Running;

        StateText = snapshot.State switch
        {
            AgentState.Running => loc.Get("Running"),
            AgentState.Idle => loc.Get("Idle"),
            AgentState.Unknown => loc.Get("NotDetected"),
            _ => loc.Get("NotDetected")
        };

        DetailText = snapshot.Evidence switch
        {
            AgentEvidence.Hook => loc.Get("Verified"),
            AgentEvidence.Process => loc.Get("Estimated"),
            _ => string.Empty
        };

        BadgeText = snapshot.State == AgentState.Running ? loc.Get("Protected") : string.Empty;
        CpuText = snapshot.CpuPercent is { } cpu ? $"{cpu:0}%" : string.Empty;
        DurationText = FormatDuration(now);
    }

    public void UpdateDuration(DateTimeOffset now) => DurationText = FormatDuration(now);

    private string FormatDuration(DateTimeOffset now)
    {
        if (!IsRunning || _since is null) return string.Empty;
        var elapsed = now - _since.Value;
        return elapsed.TotalSeconds < 1 ? string.Empty : DurationTextClock.Clock(elapsed);
    }

    private static string BuildInitials(string name)
    {
        var parts = name.Split(' ', StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length == 0) return "?";
        if (parts.Length == 1) return parts[0].Length <= 2 ? parts[0] : parts[0][..2];
        return $"{parts[0][0]}{parts[1][0]}";
    }
}

/// <summary>Separate alias so the property name does not shadow the helper.</summary>
internal static class DurationTextClock
{
    public static string Clock(TimeSpan elapsed) => DurationText.Clock(elapsed);
}
