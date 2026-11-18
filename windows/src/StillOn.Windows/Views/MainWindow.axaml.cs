using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Platform;
using StillOn.ViewModels;

namespace StillOn.Views;

public partial class MainWindow : Window
{
    public bool AllowClose { get; set; }
    private bool _uiRegistered;
    private bool _flyoutOpen;

    public MainWindow()
    {
        InitializeComponent();
        Icon = new WindowIcon(AssetLoader.Open(new Uri("avares://StillOn/Assets/StillOn.ico")));
        Deactivated += (_, _) =>
        {
            if (!_flyoutOpen) HidePopover();
        };

        if (this.FindControl<Button>("TimerButton")?.Flyout is { } flyout)
        {
            flyout.Opened += (_, _) => _flyoutOpen = true;
            flyout.Closed += (_, _) => _flyoutOpen = false;
        }
    }

    public void ShowPopover()
    {
        if (!_uiRegistered)
        {
            _uiRegistered = true;
            if (DataContext is AppState app) app.SetUiVisible(true);
        }
        Show();
        Activate();
    }

    public void HidePopover()
    {
        if (!IsVisible) return;
        Hide();
        if (_uiRegistered)
        {
            _uiRegistered = false;
            if (DataContext is AppState app) app.SetUiVisible(false);
        }
    }

    public void TogglePopover()
    {
        if (IsVisible) HidePopover();
        else ShowPopover();
    }

    protected override void OnClosing(WindowClosingEventArgs e)
    {
        if (AllowClose)
        {
            base.OnClosing(e);
            return;
        }
        e.Cancel = true;
        HidePopover();
    }

    protected override void OnKeyDown(KeyEventArgs e)
    {
        if (e.Key == Key.Escape)
        {
            HidePopover();
            e.Handled = true;
            return;
        }
        base.OnKeyDown(e);
    }
}
