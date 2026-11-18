using System.Text.Json;
using StillOn.Helper.Contracts;

namespace StillOn.Helper;

internal static class HelperPaths
{
    public static string ProgramData { get; } =
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), "StillOn");

    public static string TokenFile => Path.Combine(ProgramData, "helper.token");
    public static string BackupFile => Path.Combine(ProgramData, "lid-backup.json");
    public static string LogFile => Path.Combine(ProgramData, "helper.log");

    public static string InstallDirectory { get; } =
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), "StillOn Helper");

    public static string InstalledExecutable => Path.Combine(InstallDirectory, "StillOn.Helper.exe");

    public static void EnsureProgramData() => Directory.CreateDirectory(ProgramData);
}

internal sealed record LidBackup(uint Ac, uint Dc, DateTimeOffset AppliedAt)
{
    public static LidBackup? Read()
    {
        try
        {
            if (!File.Exists(HelperPaths.BackupFile)) return null;
            var json = File.ReadAllText(HelperPaths.BackupFile);
            return JsonSerializer.Deserialize<LidBackup>(json, HelperProtocol.Json);
        }
        catch
        {
            return null;
        }
    }

    public void Write()
    {
        HelperPaths.EnsureProgramData();
        var json = JsonSerializer.Serialize(this, HelperProtocol.Json);
        File.WriteAllText(HelperPaths.BackupFile, json);
    }

    public void Delete()
    {
        try { File.Delete(HelperPaths.BackupFile); } catch { }
    }
}

internal static class HelperLog
{
    private static readonly object Gate = new();

    public static void Write(string message)
    {
        try
        {
            HelperPaths.EnsureProgramData();
            lock (Gate)
            {
                var line = $"{DateTimeOffset.Now:yyyy-MM-dd HH:mm:ss}  {message}{Environment.NewLine}";
                File.AppendAllText(HelperPaths.LogFile, line);
                var info = new FileInfo(HelperPaths.LogFile);
                if (info.Length > 1_000_000)
                {
                    var old = HelperPaths.LogFile + ".old";
                    File.Delete(old);
                    File.Move(HelperPaths.LogFile, old);
                }
            }
        }
        catch
        {
            // Logging must never take the helper down.
        }
    }
}
