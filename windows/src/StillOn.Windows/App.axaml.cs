using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Markup.Xaml;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Styling;
using Avalonia.Threading;
using StillOn.ViewModels;
using StillOn.Views;

namespace StillOn;

public partial class App : Application
{
    public static string[] StartupArgs { get; set; } = [];

    private AppState? _state;
    private MainWindow? _main;
    private SettingsWindow? _settings;
    private TrayIcon? _tray;
    private NativeMenuItem? _trayOpen;
    private NativeMenuItem? _traySettings;
    private NativeMenuItem? _trayQuit;
    private bool _quitting;

    public override void Initialize()
    {
        AvaloniaXamlLoader.Load(this);
    }

    public override void OnFrameworkInitializationCompleted()
    {
        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
        {
            desktop.ShutdownMode = ShutdownMode.OnExplicitShutdown;
            desktop.ShutdownRequested += (_, e) =>
            {
                e.Cancel = true;
                _ = QuitAsync();
            };

            _state = new AppState();
            _state.AppearanceChanged += (_, _) => ApplyAppearance();
            _state.SettingsRequested += ShowSettings;
            _state.QuitRequested += () => _ = QuitAsync();
            _state.Loc.Changed += (_, _) => UpdateTrayText();

            _main = new MainWindow { DataContext = _state };
            PositionNearTaskbar(_main);
            CreateTray();

            var showOnLaunch = !StartupArgs.Contains("--background", StringComparer.OrdinalIgnoreCase);
            _ = InitializeAsync(showOnLaunch);
        }

        base.OnFrameworkInitializationCompleted();
    }

    private async Task InitializeAsync(bool showOnLaunch)
    {
        if (_state is null) return;
        await _state.InitializeAsync();
        ApplyAppearance();

#if DEBUG
        if (StartupArgs.Contains("--demo-engage") && _state is not null)
            await _state.DebugEngageAsync();

        var screenshot = ArgumentValue("--screenshot");
        if (screenshot is not null && _main is not null)
        {
            _main.ShowPopover();
            if (_state is not null)
            {
                var demoActive = StartupArgs.Contains("--demo-active");
                var demoDark = StartupArgs.Contains("--demo-dark");
                var demoAgent = StartupArgs.Contains("--demo-agent");
                var demoTimer = StartupArgs.Contains("--demo-timer");
                if (demoActive || demoDark || demoAgent || demoTimer)
                    _state.EnableDemo(demoActive, demoDark, demoAgent, demoTimer);
            }
            await Task.Delay(800);
            SaveScreenshot(_main, screenshot);
            await QuitAsync();
            return;
        }

        var settingsScreenshot = ArgumentValue("--screenshot-settings");
        if (settingsScreenshot is not null)
        {
            ShowSettings(SettingsTab.Power);
            await Task.Delay(600);
            if (_settings is not null) SaveScreenshot(_settings, settingsScreenshot);
            await QuitAsync();
            return;
        }

        var settingsTabShot = ArgumentValue("--screenshot-settings-tab");
        if (settingsTabShot is not null)
        {
            var tab = Enum.TryParse<SettingsTab>(settingsTabShot, true, out var parsed)
                ? parsed
                : SettingsTab.General;
            ShowSettings(tab);
            await Task.Delay(600);
            if (_settings is not null) SaveScreenshot(_settings, settingsTabShot + ".png");
            await QuitAsync();
            return;
        }
#endif

        if (showOnLaunch) _main?.ShowPopover();
    }

#if DEBUG
    private static string? ArgumentValue(string name)
    {
        var index = Array.FindIndex(StartupArgs, argument =>
            string.Equals(argument, name, StringComparison.OrdinalIgnoreCase));
        return index >= 0 && index + 1 < StartupArgs.Length ? StartupArgs[index + 1] : null;
    }

    private static void SaveScreenshot(Window window, string path)
    {
        try
        {
            var scale = 2.0;
            var width = Math.Max(1, (int)Math.Round(window.Bounds.Width * scale));
            var height = Math.Max(1, (int)Math.Round(window.Bounds.Height * scale));
            using var bitmap = new RenderTargetBitmap(new PixelSize(width, height), new Vector(96 * scale, 96 * scale));
            bitmap.Render(window);
            bitmap.Save(path);
        }
        catch (Exception exception)
        {
            Console.Error.WriteLine(exception);
        }
    }
#endif

    private void CreateTray()
    {
        _tray = new TrayIcon
        {
            Icon = new WindowIcon(AssetLoader.Open(new Uri("avares://StillOn/Assets/Tray.ico"))),
            ToolTipText = "StillOn"
        };

        var menu = new NativeMenu();
        _trayOpen = new NativeMenuItem("Open StillOn");
        _trayOpen.Click += (_, _) => Dispatcher.UIThread.Post(() => _main?.ShowPopover());
        menu.Add(_trayOpen);

        _traySettings = new NativeMenuItem("Settings…");
        _traySettings.Click += (_, _) => Dispatcher.UIThread.Post(() => ShowSettings(SettingsTab.General));
        menu.Add(_traySettings);

        menu.Add(new NativeMenuItemSeparator());

        _trayQuit = new NativeMenuItem("Quit StillOn");
        _trayQuit.Click += (_, _) => Dispatcher.UIThread.Post(() => _ = QuitAsync());
        menu.Add(_trayQuit);

        _tray.Menu = menu;
        UpdateTrayText();
        _tray.Clicked += (_, _) => Dispatcher.UIThread.Post(() => _main?.TogglePopover());
        _tray.IsVisible = true;
    }

    private void UpdateTrayText()
    {
        if (_state is null) return;
        if (_trayOpen is not null) _trayOpen.Header = _state.Loc.Get("TrayOpen");
        if (_traySettings is not null) _traySettings.Header = _state.Loc.Get("TraySettings");
        if (_trayQuit is not null) _trayQuit.Header = _state.Loc.Get("TrayQuit");
    }

    private void ShowSettings(SettingsTab tab)
    {
        if (_state is null) return;
        _state.SelectedTabIndex = (int)tab;

        if (_settings is null)
        {
            _settings = new SettingsWindow { DataContext = _state };
            _settings.Closed += (_, _) => _settings = null;
        }

        _settings.Show();
        _settings.Activate();
    }

    private void ApplyAppearance()
    {
        if (_state is null) return;
        RequestedThemeVariant = _state.Appearance switch
        {
            "light" => ThemeVariant.Light,
            "dark" => ThemeVariant.Dark,
            _ => ThemeVariant.Default
        };
    }

    private static void PositionNearTaskbar(Window window)
    {
        var screen = window.Screens.Primary ?? window.Screens.All.FirstOrDefault();
        if (screen is null) return;
        var area = screen.WorkingArea;
        var scale = screen.Scaling;
        var x = area.Right - (int)(window.Width * scale) - 12;
        var y = area.Bottom - (int)(window.Height * scale) - 12;
        window.Position = new PixelPoint(Math.Max(area.X, x), Math.Max(area.Y, y));
    }

    private async Task QuitAsync()
    {
        if (_state is null || _quitting) return;
        _quitting = true;
        if (_main is not null) _main.AllowClose = true;
        _settings?.Close();
        await _state.ShutdownAsync();
        _tray?.Dispose();
        _tray = null;
        _state = null;

        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
            desktop.Shutdown();
    }
}
