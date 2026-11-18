using StillOn.Core.Models;

namespace StillOn.Infrastructure;

public sealed class BatteryMonitor : IDisposable
{
    private bool _subscribed;

    public PowerStatus Status { get; private set; } = NativePowerStatus.Read();

    public event EventHandler? Updated;

    public void Start()
    {
        if (_subscribed || !OperatingSystem.IsWindows()) return;
        try
        {
#pragma warning disable CA1416
            Microsoft.Win32.SystemEvents.PowerModeChanged += OnPowerModeChanged;
#pragma warning restore CA1416
            _subscribed = true;
        }
        catch
        {
            // Event subscription is an optimisation; polling still works.
        }
    }

    public void Refresh()
    {
        var updated = NativePowerStatus.Read();
        if (updated == Status) return;
        Status = updated;
        Updated?.Invoke(this, EventArgs.Empty);
    }

    private void OnPowerModeChanged(object sender, Microsoft.Win32.PowerModeChangedEventArgs e)
    {
#pragma warning disable CA1416
        if (e.Mode is Microsoft.Win32.PowerModes.StatusChange or Microsoft.Win32.PowerModes.Resume)
            Refresh();
#pragma warning restore CA1416
    }

    public void Dispose()
    {
        if (!_subscribed) return;
        try
        {
#pragma warning disable CA1416
            Microsoft.Win32.SystemEvents.PowerModeChanged -= OnPowerModeChanged;
#pragma warning restore CA1416
        }
        catch { }
        _subscribed = false;
    }
}
