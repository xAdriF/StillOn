using System.Collections.ObjectModel;
using Avalonia.Threading;
using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using StillOn.Core.Logic;
using StillOn.Core.Models;
using StillOn.Helper.Contracts;
using StillOn.Infrastructure;

namespace StillOn.ViewModels;

public enum SettingsTab
{
    General,
    Power,
    Agents,
    About,
    Appearance
}

public sealed partial class AppState : ObservableObject
{
    private readonly SettingsStore _settingsStore;
    private readonly BatteryMonitor _battery = new();
    private readonly IdleSleepGuard _idleGuard = new();
    private readonly HelperClient _helper = new();
    private readonly AgentMonitor _agents;
    private readonly SemaphoreSlim _powerGate = new(1, 1);
    private readonly DispatcherTimer _evaluationTimer;
    private readonly DispatcherTimer _uiTimer;
    private bool _initializing = true;
    private bool _helperApplied;
    private int _tick;
    private int _uiTick;
#if DEBUG
    private bool _demoMode;
#endif
    private int _uiSurfaces;
    private SafetyDecision _lastSafety = SafetyDecision.Allow();

    public LocalizationService Loc { get; } = new();

    public event EventHandler? AppearanceChanged;
    public event Action<SettingsTab>? SettingsRequested;
    public event Action? QuitRequested;

    public AppState()
    {
        _settingsStore = new SettingsStore();
        _agents = new AgentMonitor(_settingsStore);

        _evaluationTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        _evaluationTimer.Tick += async (_, _) => await EvaluateAsync();

        _uiTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        _uiTimer.Tick += (_, _) => UiTick();

        _battery.Updated += (_, _) => Dispatcher.UIThread.Post(RefreshPower);
        _agents.Updated += (_, _) => Dispatcher.UIThread.Post(RefreshAgents);
        Loc.Changed += (_, _) =>
        {
            RefreshLocalized();
            RefreshAgentSettings();
        };

        LoadSettingsIntoProperties();
        VersionText = Loc.Format("Version", AppVersion);
    }

    public static string AppVersion =>
        typeof(AppState).Assembly.GetName().Version?.ToString(3) ?? "1.0.0";

    public ObservableCollection<AgentRowViewModel> RunningAgents { get; } = [];
    public ObservableCollection<AgentSettingsRow> AgentSettings { get; } = [];

    [ObservableProperty] private ProtectionState _state = ProtectionState.Inactive;
    [ObservableProperty] private ProtectionLevels _levels;
    [ObservableProperty] private string _detail = string.Empty;
    [ObservableProperty] private string? _lastError;
    [ObservableProperty] private DateTimeOffset? _engagedSince;
    [ObservableProperty] private DateTimeOffset? _timerDeadline;
    [ObservableProperty] private bool _isBusy;
    [ObservableProperty] private bool _isUiVisible;
    [ObservableProperty] private bool _helperInstalled;
    [ObservableProperty] private string _helperStatusText = string.Empty;
    [ObservableProperty] private string _lidActionText = string.Empty;
    [ObservableProperty] private string _statusText = string.Empty;
    [ObservableProperty] private string _powerLine = string.Empty;
    [ObservableProperty] private string _timerText = string.Empty;
    [ObservableProperty] private string _timerShortText = string.Empty;
    [ObservableProperty] private string _maxSessionText = string.Empty;
    [ObservableProperty] private string _warningsText = string.Empty;
    [ObservableProperty] private bool _hasWarnings;
    [ObservableProperty] private string _statusDetailText = string.Empty;
    [ObservableProperty] private bool _hasStatusDetail;
    [ObservableProperty] private bool _hasRunningAgents;
    [ObservableProperty] private bool _closedLidEnabled = true;
    [ObservableProperty] private string _agentHeaderText = string.Empty;
    [ObservableProperty] private string _versionText = string.Empty;
    [ObservableProperty] private string _message = string.Empty;
    [ObservableProperty] private bool _isMessageVisible;
    [ObservableProperty] private int _selectedTabIndex;
    [ObservableProperty] private int _batteryFloor = 20;
    [ObservableProperty] private bool _allowOnBattery = true;
    [ObservableProperty] private bool _requireAdapter;
    [ObservableProperty] private int _maxProtectionMinutes = 240;
    [ObservableProperty] private string _language = "system";
    [ObservableProperty] private string _appearance = "system";
    [ObservableProperty] private bool _startAtLogin;

    public bool IsProtecting => Levels != ProtectionLevels.None;
    public bool HasClosedLid => Levels.HasFlag(ProtectionLevels.ClosedLid);
    public bool CanStartProtection => !IsBusy;
    public PowerStatus Power => _battery.Status;

    partial void OnLevelsChanged(ProtectionLevels value)
    {
        OnPropertyChanged(nameof(IsProtecting));
        OnPropertyChanged(nameof(HasClosedLid));
        UpdateEvaluationTimer();
    }

    partial void OnStateChanged(ProtectionState value) => RefreshLocalized();

    partial void OnBatteryFloorChanged(int value) => SaveSetting(settings => settings.BatteryFloor = value);
    partial void OnAllowOnBatteryChanged(bool value) => SaveSetting(settings => settings.AllowOnBattery = value);
    partial void OnRequireAdapterChanged(bool value) => SaveSetting(settings => settings.RequireAdapter = value);
    partial void OnMaxProtectionMinutesChanged(int value)
    {
        SaveSetting(settings => settings.MaxProtectionMinutes = Math.Clamp(value, 0, 1_440));
        OnPropertyChanged(nameof(MaxDurationIndex));
    }

    partial void OnClosedLidEnabledChanged(bool value)
    {
        SaveSetting(settings => settings.ClosedLidEnabled = value);
        if (_initializing) return;
        _ = HandleClosedLidSettingAsync(value);
    }

    public int LanguageIndex
    {
        get => Language switch { "en" => 1, "es" => 2, _ => 0 };
        set
        {
            var next = value switch { 1 => "en", 2 => "es", _ => "system" };
            if (next == Language) return;
            Language = next;
            OnPropertyChanged();
        }
    }

    public int AppearanceIndex
    {
        get => Appearance switch { "light" => 1, "dark" => 2, _ => 0 };
        set
        {
            var next = value switch { 1 => "light", 2 => "dark", _ => "system" };
            if (next == Appearance) return;
            Appearance = next;
            OnPropertyChanged();
        }
    }

    public int MaxDurationIndex
    {
        get => MaxProtectionMinutes switch
        {
            0 => 0,
            <= 60 => 1,
            <= 120 => 2,
            <= 240 => 3,
            <= 480 => 4,
            _ => 5
        };
        set
        {
            MaxProtectionMinutes = value switch
            {
                0 => 0,
                1 => 60,
                2 => 120,
                3 => 240,
                4 => 480,
                _ => 1_440
            };
            OnPropertyChanged();
        }
    }

    partial void OnLanguageChanged(string value)
    {
        if (_initializing) return;
        SaveSetting(settings => settings.Language = value);
        Loc.Apply(value);
        OnPropertyChanged(nameof(LanguageIndex));
    }

    partial void OnAppearanceChanged(string value)
    {
        if (_initializing) return;
        SaveSetting(settings => settings.Appearance = value);
        AppearanceChanged?.Invoke(this, EventArgs.Empty);
        OnPropertyChanged(nameof(AppearanceIndex));
    }

    partial void OnStartAtLoginChanged(bool value)
    {
        if (_initializing) return;
        SaveSetting(settings => settings.StartAtLogin = value);
        StartupService.SetEnabled(value);
    }

    public async Task InitializeAsync()
    {
        Loc.Apply(Language);
        AppearanceChanged?.Invoke(this, EventArgs.Empty);

        _battery.Start();
        _battery.Refresh();
        RefreshLocalized();
        RefreshAgentSettings();

        if (StartAtLogin) StartupService.SetEnabled(true);

        await RefreshHelperStatusAsync();

        var deadline = _settingsStore.Current.TimerDeadline;
        if (deadline is { } value && value > DateTimeOffset.Now)
        {
            TimerDeadline = value;
            await EngageAsync();
        }
        else if (deadline is not null)
        {
            ClearTimerInternal();
        }
        else if (HelperInstalled)
        {
            // A previous session may have crashed without restoring the lid
            // action. The helper's own lease also covers this; this is a
            // second, immediate repair path at app start.
            var status = await _helper.StatusAsync();
            if (status.Ok && status.Applied)
                await _helper.RestoreAsync();
        }

        RefreshLocalized();
        _initializing = false;
    }

    public void SetUiVisible(bool visible)
    {
        var wasVisible = _uiSurfaces > 0;
        _uiSurfaces = Math.Max(0, _uiSurfaces + (visible ? 1 : -1));
        var isVisible = _uiSurfaces > 0;
        if (wasVisible == isVisible) return;

        IsUiVisible = isVisible;
        _agents.SetForeground(isVisible);
        if (isVisible)
        {
            _battery.Refresh();
            RefreshPower();
            _uiTimer.Start();
        }
        else
        {
            _uiTimer.Stop();
        }
    }

    public async Task ShutdownAsync()
    {
        _evaluationTimer.Stop();
        _uiTimer.Stop();
        _agents.SetForeground(false);
        _idleGuard.Release();
        if (HelperInstalled || _helperApplied)
            await _helper.RestoreAsync();
        _battery.Dispose();
    }

    [RelayCommand]
    private async Task ToggleProtectionAsync()
    {
        if (IsBusy) return;
        if (IsProtecting)
        {
            ClearTimerInternal();
            await DisengageAsync(Loc.Get("StatusInactive"), attention: false);
        }
        else
        {
            await EngageAsync();
        }
    }

    [RelayCommand]
    private async Task StartTimerAsync(string minutesText)
    {
        if (IsBusy) return;
        if (!int.TryParse(minutesText, out var minutes)) return;
        var deadline = ProtectionTimer.DeadlineFromNow(minutes, DateTimeOffset.Now);
        TimerDeadline = deadline;
        _settingsStore.SaveTimerDeadline(deadline);
        if (!IsProtecting) await EngageAsync();
        if (!IsProtecting)
        {
            ClearTimerInternal();
            return;
        }
        RefreshLocalized();
        UpdateEvaluationTimer();
    }

    [RelayCommand]
    private async Task ClearTimerAsync()
    {
        ClearTimerInternal();
        RefreshLocalized();
        if (!IsProtecting) _evaluationTimer.Stop();
        await Task.CompletedTask;
    }

    [RelayCommand]
    private void ShowSettings(string tab)
    {
        SelectedTabIndex = Enum.TryParse<SettingsTab>(tab, true, out var parsed) ? (int)parsed : 0;
        SettingsRequested?.Invoke(parsed);
    }

    [RelayCommand]
    private void Quit() => QuitRequested?.Invoke();

    [RelayCommand]
    private async Task InstallHelperAsync()
    {
        if (IsBusy) return;
        IsBusy = true;
        ShowMessage(string.Empty);
        try
        {
            var result = await _helper.InstallAsync();
            if (result.Ok)
            {
                HelperInstalled = true;
                await RefreshHelperStatusAsync();
                ShowMessage(Loc.Get("HelperInstalled"));
                await UpgradeToClosedLidAsync();
            }
            else
            {
                ShowMessage(Loc.Format("HelperInstallFailed", result.Error ?? "unknown error"));
            }
        }
        finally
        {
            IsBusy = false;
        }
    }

    [RelayCommand]
    private async Task RemoveHelperAsync()
    {
        if (IsBusy) return;
        IsBusy = true;
        try
        {
            await _helper.RestoreAsync();
            var result = await _helper.UninstallAsync();
            if (result.Ok)
            {
                HelperInstalled = false;
                _helperApplied = false;
                if (HasClosedLid)
                {
                    Levels &= ~ProtectionLevels.ClosedLid;
                    State = Levels == ProtectionLevels.None ? ProtectionState.Inactive : ProtectionState.LimitedSupport;
                    Detail = Loc.Get("LidUnavailable");
                }
                await RefreshHelperStatusAsync();
                ShowMessage(Loc.Get("HelperRemoved"));
            }
            else
            {
                ShowMessage(Loc.Format("HelperInstallFailed", result.Error ?? "unknown error"));
            }
        }
        finally
        {
            IsBusy = false;
        }
    }

    [RelayCommand]
    private void ToggleAgent(string id)
    {
        var row = AgentSettings.FirstOrDefault(item => item.Id == id);
        if (row is null) return;
        _agents.SetEnabled(id, !row.IsEnabled);
        RefreshAgentSettings();
    }

    [RelayCommand]
    private void ToggleHook(string id)
    {
        try
        {
            var installed = HookInstalled(id);
            switch (id)
            {
                case "claude":
                    if (installed) ClaudeHookInstaller.Uninstall();
                    else ClaudeHookInstaller.Install();
                    break;
                case "codex":
                    if (installed) CodexNotifyInstaller.Uninstall();
                    else if (!CodexNotifyInstaller.Install())
                        throw new InvalidOperationException("Codex already has a notify command.");
                    break;
                case "opencode":
                    if (installed) OpenCodePluginInstaller.Uninstall();
                    else OpenCodePluginInstaller.Install();
                    break;
                default:
                    return;
            }

            RefreshAgentSettings();
            ShowMessage(HookInstalled(id) ? Loc.Get("HookInstalled") : Loc.Get("HookRemoved"));
        }
        catch (Exception exception)
        {
            ShowMessage(Loc.Format("HookInstallFailed", exception.Message));
        }
    }

    [RelayCommand]
    private void RestorePowerDefaults()
    {
        BatteryFloor = 20;
        AllowOnBattery = true;
        RequireAdapter = false;
        MaxProtectionMinutes = 240;
        RefreshLocalized();
    }

    [RelayCommand]
    private async Task ResetAsync()
    {
        IsBusy = true;
        try
        {
            ClearTimerInternal();
            await DisengageAsync(Loc.Get("StatusInactive"), attention: false);
            await _helper.UninstallAsync();
            _settingsStore.Update(settings =>
            {
                var fresh = new StillOnSettings();
                settings.AllowOnBattery = fresh.AllowOnBattery;
                settings.RequireAdapter = fresh.RequireAdapter;
                settings.BatteryFloor = fresh.BatteryFloor;
                settings.MaxProtectionMinutes = fresh.MaxProtectionMinutes;
                settings.ClosedLidEnabled = fresh.ClosedLidEnabled;
                settings.StartAtLogin = fresh.StartAtLogin;
                settings.TimerDeadline = null;
            });
            StartupService.SetEnabled(false);
        }
        finally
        {
            IsBusy = false;
            QuitRequested?.Invoke();
        }
    }

#if DEBUG
    public Task DebugEngageAsync() => EngageAsync();

    public void EnableDemo(bool active, bool dark, bool withAgent, bool withTimer)
    {
        _demoMode = true;
        if (dark)
        {
            var previous = _initializing;
            _initializing = true;
            Appearance = "dark";
            _initializing = previous;
            AppearanceChanged?.Invoke(this, EventArgs.Empty);
        }

        if (active)
        {
            HelperInstalled = true;
            Levels = ProtectionLevels.IdleSleep | ProtectionLevels.ClosedLid;
            State = ProtectionState.Active;
            EngagedSince = DateTimeOffset.Now.AddMinutes(-8);
            LidActionText = Loc.Get("LidDoNothing");
        }

        if (withTimer)
            TimerDeadline = DateTimeOffset.Now.AddMinutes(45);

        if (withAgent)
        {
            var now = DateTimeOffset.Now;
            var snapshot = new AgentSnapshot(
                AgentCatalog.ClaudeCode,
                AgentState.Running,
                AgentEvidence.Hook,
                AgentConfidence.Verified,
                4242,
                34,
                now.AddMinutes(-8),
                "hook");
            RunningAgents.Add(new AgentRowViewModel(snapshot, Loc, now));
            HasRunningAgents = true;
        }

        RefreshLocalized();
    }
#endif

    public async Task RefreshHelperStatusAsync()
    {
        var status = await _helper.StatusAsync();
        HelperInstalled = status.Ok && status.Installed;
        _helperApplied = status.Ok && status.Applied;
        HelperStatusText = HelperInstalled ? Loc.Get("ClosedLidReady") : Loc.Get("HelperNotInstalled");
        LidActionText = status.Ok && status.AcLid is { } ac
            ? LidActionName(ac)
            : Loc.Get("HelperNotInstalled");
        if (IsProtecting && !HasClosedLid && _helperApplied)
            Levels |= ProtectionLevels.ClosedLid;
    }

    public string DiagnosticsText()
    {
        var status = Power;
        var lines = new List<string>
        {
            $"StillOn {AppVersion} — diagnostics",
            Environment.OSVersion.VersionString,
            $"State: {State}",
            $"Levels: {Levels}",
            $"Helper installed: {HelperInstalled}",
            $"Lid action: {LidActionText}",
            $"Battery: {status.BatteryPercent?.ToString() ?? "unknown"}% " +
            $"({(status.IsOnAC ? "AC" : "battery")}, charging={status.IsCharging}, saver={status.IsBatterySaver})",
            $"Timer: {TimerDeadline?.ToString("O") ?? "none"}",
            string.Empty,
            "Agents:"
        };
        lines.AddRange(AgentCatalog.All(_settingsStore.Current.CustomAgents).Select(agent =>
        {
            var snapshot = _agents.Snapshots.FirstOrDefault(item => item.Descriptor.Id == agent.Id);
            return $"  {agent.DisplayName}: {snapshot?.State.ToString() ?? "NotDetected"} " +
                   $"({snapshot?.Evidence.ToString() ?? "None"})";
        }));
        return string.Join(Environment.NewLine, lines);
    }

    private async Task EngageAsync()
    {
        await _powerGate.WaitAsync();
        try
        {
            if (IsProtecting) return;
            State = ProtectionState.Activating;
            Detail = string.Empty;

            var decision = SafetyPolicy.Evaluate(BuildSafetyInput(engaged: false, lidClosed: Power.LidClosed));
            _lastSafety = decision;
            if (!decision.IsAllowed)
            {
                State = ProtectionState.AttentionRequired;
                Detail = LocalizeDecision(decision, engaged: false);
                RefreshLocalized();
                return;
            }

            _idleGuard.Acquire();
            var levels = ProtectionLevels.IdleSleep;

            await RefreshHelperStatusAsync();
            if (HelperInstalled && ClosedLidEnabled)
            {
                var applied = await _helper.ApplyAsync(HelperProtocol.DefaultLeaseSeconds);
                if (applied.Ok && applied.Applied)
                {
                    levels |= ProtectionLevels.ClosedLid;
                    _helperApplied = true;
                }
                else
                {
                    Detail = applied.Error ?? Loc.Get("LidUnavailable");
                }
            }
            else if (!ClosedLidEnabled)
            {
                Detail = Loc.Get("ClosedLidOff");
            }
            else if (!HelperInstalled)
            {
                Detail = Loc.Get("ClosedLidDetail");
            }

            Levels = levels;
            State = levels.HasFlag(ProtectionLevels.ClosedLid)
                ? ProtectionState.Active
                : ProtectionState.LimitedSupport;
            EngagedSince = DateTimeOffset.Now;
            if (string.IsNullOrWhiteSpace(Detail) && State == ProtectionState.LimitedSupport)
                Detail = Loc.Get("ClosedLidDetail");

            UpdateEvaluationTimer();
            _tick = 0;
            RefreshLocalized();
        }
        finally
        {
            _powerGate.Release();
        }
    }

    private async Task HandleClosedLidSettingAsync(bool enabled)
    {
        if (!IsProtecting || !HelperInstalled) return;
        if (enabled)
        {
            await UpgradeToClosedLidAsync();
            return;
        }

        await _helper.RestoreAsync();
        _helperApplied = false;
        Levels &= ~ProtectionLevels.ClosedLid;
        State = ProtectionState.LimitedSupport;
        Detail = Loc.Get("LidUnavailable");
        RefreshLocalized();
    }

    private async Task UpgradeToClosedLidAsync()
    {
        if (!IsProtecting || HasClosedLid || !HelperInstalled || !ClosedLidEnabled) return;
        var applied = await _helper.ApplyAsync(HelperProtocol.DefaultLeaseSeconds);
        if (applied.Ok && applied.Applied)
        {
            _helperApplied = true;
            Levels |= ProtectionLevels.ClosedLid;
            State = ProtectionState.Active;
            Detail = string.Empty;
            RefreshLocalized();
        }
    }

    private async Task DisengageAsync(string reason, bool attention)
    {
        await _powerGate.WaitAsync();
        try
        {
            if (IsProtecting || _helperApplied)
                await _helper.RestoreAsync();

            _idleGuard.Release();
            _helperApplied = false;
            Levels = ProtectionLevels.None;
            EngagedSince = null;
            State = attention ? ProtectionState.AttentionRequired : ProtectionState.Inactive;
            Detail = reason;
            UpdateEvaluationTimer();
            RefreshLocalized();
        }
        finally
        {
            _powerGate.Release();
        }
    }

    private async Task EvaluateAsync()
    {
        _tick++;
        if (!IsProtecting && TimerDeadline is null) return;

        _battery.Refresh();
        var engaged = IsProtecting;

        if (engaged)
        {
            var decision = SafetyPolicy.Evaluate(BuildSafetyInput(engaged: true, lidClosed: Power.LidClosed));
            _lastSafety = decision;
            if (decision.Action == SafetyAction.Stop)
            {
                ClearTimerInternal();
                await DisengageAsync(LocalizeDecision(decision, engaged: true), attention: true);
                return;
            }

            var maxMinutes = _settingsStore.Current.MaxProtectionMinutes;
            if (maxMinutes > 0 && EngagedSince is { } since
                && DateTimeOffset.Now - since > TimeSpan.FromMinutes(maxMinutes))
            {
                ClearTimerInternal();
                await DisengageAsync(Loc.Format("MaxDurationReached", maxMinutes), attention: true);
                return;
            }

            if (HasClosedLid && _tick % 15 == 0)
            {
                var renewed = await _helper.RenewAsync(HelperProtocol.DefaultLeaseSeconds);
                if (!renewed.Ok)
                {
                    Levels &= ~ProtectionLevels.ClosedLid;
                    _helperApplied = false;
                    State = ProtectionState.LimitedSupport;
                    Detail = renewed.Error ?? Loc.Get("LidUnavailable");
                }
            }
        }

        if (TimerDeadline is { } deadline && DateTimeOffset.Now >= deadline)
        {
            ClearTimerInternal();
            await DisengageAsync(Loc.Get("NormalSleepRestored"), attention: false);
            Detail = Loc.Get("TimerFinishedTitle");
            return;
        }

        RefreshLocalized();
        RefreshAgents();
    }

    private void UiTick()
    {
        _uiTick++;
        RefreshLocalized();
        var now = DateTimeOffset.Now;
        foreach (var agent in RunningAgents) agent.UpdateDuration(now);
        if (_uiTick % 30 == 0) _battery.Refresh();
    }

    private void RefreshAgents()
    {
#if DEBUG
        if (_demoMode) return;
#endif
        var snapshots = _agents.Snapshots;
        var running = snapshots
            .Where(snapshot => snapshot.State == AgentState.Running)
            .Select(snapshot => new AgentRowViewModel(snapshot, Loc, DateTimeOffset.Now))
            .ToList();

        RunningAgents.Clear();
        foreach (var row in running) RunningAgents.Add(row);

        HasRunningAgents = running.Count > 0;
        AgentHeaderText = Loc.Format("AgentsWorking", running.Count);
        RefreshLocalized();
    }

    private void RefreshPower() => RefreshLocalized();

    private void RefreshLocalized()
    {
        StatusText = Loc.Get(State switch
        {
            ProtectionState.Active => "StatusActive",
            ProtectionState.LimitedSupport => "StatusLimited",
            ProtectionState.AttentionRequired => "StatusAttention",
            ProtectionState.Error => "StatusError",
            ProtectionState.Activating => "StatusActivating",
            ProtectionState.Unsupported => "StatusUnsupported",
            _ => "StatusInactive"
        });

        var status = Power;
        var source = status.IsOnAC
            ? Loc.Get("AcPower")
            : status.IsCharging ? Loc.Get("Charging") : Loc.Get("Battery");
        PowerLine = status.BatteryPercent is { } percent
            ? Loc.Format("BatteryLine", percent, source)
            : source;

        var remaining = ProtectionTimer.Remaining(TimerDeadline, DateTimeOffset.Now);
        TimerText = remaining is { } value
            ? Loc.Format("EndsIn", DurationText.Countdown(value))
            : Loc.Get("NoLimit");
        TimerShortText = remaining is { } shortValue
            ? DurationText.Countdown(shortValue)
            : Loc.Get("NoLimit");

        MaxSessionText = _settingsStore.Current.MaxProtectionMinutes > 0
            ? Loc.Format("MaxSession", _settingsStore.Current.MaxProtectionMinutes)
            : string.Empty;

        var warnings = LocalizeWarnings(_lastSafety);
        WarningsText = string.Join(Environment.NewLine, warnings);
        HasWarnings = warnings.Count > 0;

        StatusDetailText = State is ProtectionState.AttentionRequired
            or ProtectionState.Error
            or ProtectionState.LimitedSupport
            ? Detail
            : string.Empty;
        HasStatusDetail = !string.IsNullOrWhiteSpace(StatusDetailText);

        HelperStatusText = HelperInstalled ? Loc.Get("ClosedLidReady") : Loc.Get("HelperNotInstalled");
        AgentHeaderText = Loc.Format("AgentsWorking", RunningAgents.Count);
        VersionText = Loc.Format("Version", AppVersion);
        OnPropertyChanged(nameof(IsProtecting));
    }

    private void RefreshAgentSettings()
    {
        AgentSettings.Clear();
        var settings = _settingsStore.Current;
        var disabled = settings.DisabledAgents.ToHashSet(StringComparer.OrdinalIgnoreCase);

        foreach (var descriptor in AgentCatalog.All(settings.CustomAgents))
        {
            var id = descriptor.Id;
            AgentSettings.Add(new AgentSettingsRow(
                descriptor,
                enabled: !disabled.Contains(id),
                hookInstalled: HookInstalled(id),
                supportsHookInstall: id is "claude" or "codex" or "opencode",
                Loc,
                setEnabled: enabled => _agents.SetEnabled(id, enabled),
                toggleHook: () => ToggleHook(id)));
        }
    }

    private void LoadSettingsIntoProperties()
    {
        var settings = _settingsStore.Current;
        BatteryFloor = settings.BatteryFloor;
        AllowOnBattery = settings.AllowOnBattery;
        RequireAdapter = settings.RequireAdapter;
        MaxProtectionMinutes = settings.MaxProtectionMinutes;
        ClosedLidEnabled = settings.ClosedLidEnabled;
        Language = settings.Language;
        Appearance = settings.Appearance;
        StartAtLogin = settings.StartAtLogin || StartupService.IsEnabled;
        _initializing = false;
    }

    private void SaveSetting(Action<StillOnSettings> change)
    {
        if (_initializing) return;
        _settingsStore.Update(change);
    }

    private void ClearTimerInternal()
    {
        TimerDeadline = null;
        _settingsStore.SaveTimerDeadline(null);
    }

    private void UpdateEvaluationTimer()
    {
        if (IsProtecting || TimerDeadline is not null)
            _evaluationTimer.Start();
        else
            _evaluationTimer.Stop();
    }

    private SafetyInput BuildSafetyInput(bool engaged, bool lidClosed)
    {
        var status = _settingsStore.Current;
        return new SafetyInput(
            Power.HasBattery,
            Power.BatteryPercent,
            Power.IsCharging,
            Power.IsOnAC,
            status.AllowOnBattery,
            status.RequireAdapter,
            status.BatteryFloor,
            Power.Thermal,
            Power.IsBatterySaver,
            lidClosed,
            engaged);
    }

    private string LocalizeDecision(SafetyDecision decision, bool engaged)
    {
        return decision.Reason switch
        {
            SafetyReason.AdapterRequired => Loc.Get("AdapterRequired"),
            SafetyReason.BatteryDisabled => Loc.Get("BatteryDisabled"),
            SafetyReason.BatteryFloor => Loc.Format(
                "BatteryFloorStopped",
                decision.BatteryPercent ?? 0,
                decision.BatteryFloor ?? 0),
            SafetyReason.ThermalCritical => Loc.Get("ThermalCriticalStopped"),
            _ => engaged ? Loc.Get("ProtectionStopped") : Loc.Get("ProtectionBlocked")
        };
    }

    private List<string> LocalizeWarnings(SafetyDecision decision)
    {
        var warnings = new List<string>();
        foreach (var warning in decision.Warnings)
        {
            switch (warning)
            {
                case SafetyWarning.BatteryLow:
                    warnings.Add(Loc.Format("BatteryLow", Power.BatteryPercent ?? 0));
                    break;
                case SafetyWarning.OnBattery:
                    warnings.Add(Loc.Get("OnBatteryWarning"));
                    break;
                case SafetyWarning.OnBatteryLidClosed:
                    warnings.Add(Loc.Get("OnBatteryLidWarning"));
                    break;
                case SafetyWarning.ThermalWarm:
                    warnings.Add(Loc.Get("ThermalWarmWarning"));
                    break;
                case SafetyWarning.BatterySaver:
                    warnings.Add(Loc.Get("BatterySaverWarning"));
                    break;
                case SafetyWarning.LidInBag:
                    warnings.Add(Loc.Get("LidBagWarning"));
                    break;
            }
        }
        return warnings;
    }

    private string LidActionName(int value) => value switch
    {
        0 => Loc.Get("LidDoNothing"),
        1 => Loc.Get("LidSleep"),
        2 => Loc.Get("LidHibernate"),
        3 => Loc.Get("LidShutdown"),
        _ => Loc.Get("LidDoNothing")
    };

    private static bool HookInstalled(string id) => id switch
    {
        "claude" => ClaudeHookInstaller.IsInstalled(),
        "codex" => CodexNotifyInstaller.IsInstalled(),
        "opencode" => OpenCodePluginInstaller.IsInstalled(),
        _ => false
    };

    private async void ShowMessage(string message)
    {
        Message = message;
        IsMessageVisible = !string.IsNullOrWhiteSpace(message);
        if (!IsMessageVisible) return;
        await Task.Delay(TimeSpan.FromSeconds(6));
        if (Message == message) IsMessageVisible = false;
    }
}
