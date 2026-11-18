using System.Text.Json;
using StillOn.Core.Models;

namespace StillOn.Infrastructure;

/// <summary>
/// JSON settings next to the app's local data. Writes are atomic and the file
/// is small enough to rewrite on every change.
/// </summary>
public sealed class SettingsStore
{
    private static readonly JsonSerializerOptions Json = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        WriteIndented = true
    };

    private readonly object _gate = new();
    private StillOnSettings _settings;

    public SettingsStore()
    {
        _settings = Load();
    }

    public StillOnSettings Current
    {
        get
        {
            lock (_gate) return _settings.Clone();
        }
    }

    public event EventHandler? Changed;

    public void Update(Action<StillOnSettings> change)
    {
        lock (_gate)
        {
            change(_settings);
            Save();
        }
        Changed?.Invoke(this, EventArgs.Empty);
    }

    public void SaveTimerDeadline(DateTimeOffset? deadline)
    {
        Update(settings => settings.TimerDeadline = deadline);
    }

    private StillOnSettings Load()
    {
        try
        {
            if (!File.Exists(AppPaths.SettingsFile)) return new StillOnSettings();
            var json = File.ReadAllText(AppPaths.SettingsFile);
            return JsonSerializer.Deserialize<StillOnSettings>(json, Json) ?? new StillOnSettings();
        }
        catch
        {
            return new StillOnSettings();
        }
    }

    private void Save()
    {
        try
        {
            AppPaths.EnsureDataDirectory();
            var json = JsonSerializer.Serialize(_settings, Json);
            var temporary = AppPaths.SettingsFile + ".tmp";
            File.WriteAllText(temporary, json);
            File.Move(temporary, AppPaths.SettingsFile, overwrite: true);
        }
        catch
        {
            // Settings must never crash the tray app. The next write retries.
        }
    }
}
