using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using StillOn.Core.Models;
using StillOn.Infrastructure;

namespace StillOn.ViewModels;

public sealed partial class AgentSettingsRow : ObservableObject
{
    private readonly Action<bool> _setEnabled;
    private readonly Action _toggleHook;
    private bool _suppress;

    public AgentSettingsRow(
        AgentDescriptor descriptor,
        bool enabled,
        bool hookInstalled,
        bool supportsHookInstall,
        LocalizationService loc,
        Action<bool> setEnabled,
        Action toggleHook)
    {
        Descriptor = descriptor;
        _setEnabled = setEnabled;
        _toggleHook = toggleHook;
        _suppress = true;
        IsEnabled = enabled;
        _suppress = false;
        HookInstalled = hookInstalled;
        SupportsHookInstall = supportsHookInstall;
        HookText = hookInstalled ? loc.Get("HookActive") : loc.Get("HookMissing");
        ToggleHookText = hookInstalled ? loc.Get("RemoveHook") : loc.Get("InstallHook");
        Description = descriptor.DetectionQuality switch
        {
            "hook" => loc.Get("HookBased"),
            "mixed" => loc.Get("MixedDetection"),
            "custom" => loc.Get("CustomProcess"),
            _ => loc.Get("ProcessOnly")
        };
    }

    public AgentDescriptor Descriptor { get; }
    public string Id => Descriptor.Id;
    public string Name => Descriptor.DisplayName;
    public string Initials => Descriptor.ShortName.Length <= 2
        ? Descriptor.ShortName
        : Descriptor.ShortName[..2];
    public string Description { get; }
    public bool SupportsHookInstall { get; }
    public bool HookInstalled { get; }

    [ObservableProperty] private bool _isEnabled;
    [ObservableProperty] private string _hookText = string.Empty;
    [ObservableProperty] private string _toggleHookText = string.Empty;

    partial void OnIsEnabledChanged(bool value)
    {
        if (_suppress) return;
        _setEnabled(value);
    }

    [RelayCommand]
    private void ToggleHook() => _toggleHook();

    public void RefreshHook(bool installed, LocalizationService loc)
    {
        HookText = installed ? loc.Get("HookActive") : loc.Get("HookMissing");
        ToggleHookText = installed ? loc.Get("RemoveHook") : loc.Get("InstallHook");
    }
}
