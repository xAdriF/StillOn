using Avalonia.Controls;
using Avalonia.Interactivity;
using StillOn.ViewModels;

namespace StillOn.Views;

public partial class SettingsWindow : Window
{
    private bool _uiRegistered;

    public SettingsWindow()
    {
        InitializeComponent();
        Opened += (_, _) =>
        {
            if (_uiRegistered) return;
            _uiRegistered = true;
            if (DataContext is AppState app) app.SetUiVisible(true);
        };
        Closed += (_, _) =>
        {
            if (!_uiRegistered) return;
            _uiRegistered = false;
            if (DataContext is AppState app) app.SetUiVisible(false);
        };
    }

    private async void OnCopyDiagnostics(object? sender, RoutedEventArgs e)
    {
        if (DataContext is not AppState app) return;
        var clipboard = TopLevel.GetTopLevel(this)?.Clipboard;
        if (clipboard is null) return;
        await clipboard.SetTextAsync(app.DiagnosticsText());
    }
}
