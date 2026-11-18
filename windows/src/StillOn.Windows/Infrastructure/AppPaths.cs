namespace StillOn.Infrastructure;

public static class AppPaths
{
    // Keep local preview data separate from the macOS app on a development Mac.
    private static string FolderName => OperatingSystem.IsWindows() ? "StillOn" : "StillOn-Windows";

    public static string DataDirectory { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), FolderName);

    public static string SettingsFile => Path.Combine(DataDirectory, "settings.json");
    public static string EventsDirectory => Path.Combine(DataDirectory, "AgentEvents");
    public static string LogFile => Path.Combine(DataDirectory, "stillon.log");

    public static string CommonDirectory { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), FolderName);

    public static string HelperTokenFile => Path.Combine(CommonDirectory, "helper.token");
    public static string HelperBackupFile => Path.Combine(CommonDirectory, "lid-backup.json");

    public static string BundledHelper { get; } = Path.Combine(
        AppContext.BaseDirectory, "helper", "StillOn.Helper.exe");

    public static string Executable { get; } =
        Environment.ProcessPath ?? Path.Combine(AppContext.BaseDirectory, "StillOn.exe");

    public static void EnsureDataDirectory() => Directory.CreateDirectory(DataDirectory);
    public static void EnsureEventsDirectory() => Directory.CreateDirectory(EventsDirectory);
}
