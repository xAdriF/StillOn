using System.Diagnostics;
using System.Security.Cryptography;
using System.Security.Principal;
using System.Text;
using StillOn.Helper.Contracts;

namespace StillOn.Helper;

internal static class Installer
{
    public static int Install()
    {
        if (!IsAdministrator())
        {
            Console.Error.WriteLine("Administrator approval is required.");
            return 5;
        }

        try
        {
            HelperPaths.EnsureProgramData();
            Directory.CreateDirectory(HelperPaths.InstallDirectory);

            StopService(quiet: true);
            DeleteService(quiet: true);

            var source = Environment.ProcessPath
                         ?? throw new InvalidOperationException("Cannot locate the helper executable.");
            File.Copy(source, HelperPaths.InstalledExecutable, overwrite: true);

            var token = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
            File.WriteAllText(HelperPaths.TokenFile, token, new UTF8Encoding(false));
            RestrictTokenFile();

            // A stale backup from a previous install is restored before the
            // service takes ownership of the setting.
            var stale = LidBackup.Read();
            if (stale is not null)
            {
                NativePower.TryWriteLidAction(stale.Ac, stale.Dc, out _);
                stale.Delete();
            }

            var create = Run("sc.exe",
                "create", HelperProtocol.ServiceName,
                "binPath=", $"\"{HelperPaths.InstalledExecutable}\"",
                "start=", "auto",
                "DisplayName=", "StillOn helper");
            if (create.ExitCode != 0)
            {
                Console.Error.WriteLine(create.Output);
                return 1;
            }

            Run("sc.exe", "description", HelperProtocol.ServiceName,
                "Keeps StillOn's closed-lid protection working and restores the lid action when it ends.");
            Run("sc.exe", "failure", HelperProtocol.ServiceName,
                "reset=", "86400", "actions=", "restart/5000/restart/5000/restart/5000");

            var start = Run("sc.exe", "start", HelperProtocol.ServiceName);
            if (start.ExitCode != 0)
            {
                Console.Error.WriteLine(start.Output);
                return 1;
            }

            Thread.Sleep(800);
            Console.WriteLine("StillOn helper installed.");
            return 0;
        }
        catch (Exception exception)
        {
            Console.Error.WriteLine(exception.Message);
            return 1;
        }
    }

    public static int Uninstall()
    {
        if (!IsAdministrator())
        {
            Console.Error.WriteLine("Administrator approval is required.");
            return 5;
        }

        try
        {
            StopService(quiet: true);
            DeleteService(quiet: true);

            var backup = LidBackup.Read();
            if (backup is not null)
            {
                NativePower.TryWriteLidAction(backup.Ac, backup.Dc, out _);
                backup.Delete();
            }

            TryDelete(HelperPaths.TokenFile);
            TryDelete(HelperPaths.BackupFile);
            TryDelete(HelperPaths.InstallDirectory);
            Console.WriteLine("StillOn helper removed.");
            return 0;
        }
        catch (Exception exception)
        {
            Console.Error.WriteLine(exception.Message);
            return 1;
        }
    }

    private static bool IsAdministrator()
    {
        using var identity = WindowsIdentity.GetCurrent();
        return new WindowsPrincipal(identity).IsInRole(WindowsBuiltInRole.Administrator);
    }

    private static void RestrictTokenFile()
    {
        Run("icacls.exe", HelperPaths.TokenFile,
            "/inheritance:r",
            "/grant:r", "*S-1-5-18:F",
            "/grant:r", "*S-1-5-32-544:F",
            "/grant:r", "*S-1-5-32-545:R");
    }

    private static void StopService(bool quiet)
    {
        var result = Run("sc.exe", "stop", HelperProtocol.ServiceName);
        if (!quiet && result.ExitCode != 0) Console.Error.WriteLine(result.Output);
        try
        {
            using var service = new System.ServiceProcess.ServiceController(HelperProtocol.ServiceName);
            service.WaitForStatus(System.ServiceProcess.ServiceControllerStatus.Stopped,
                TimeSpan.FromSeconds(5));
        }
        catch
        {
            // The service may not exist yet (first install) or may already be gone.
        }
    }

    private static void DeleteService(bool quiet)
    {
        var result = Run("sc.exe", "delete", HelperProtocol.ServiceName);
        if (!quiet && result.ExitCode != 0) Console.Error.WriteLine(result.Output);
        Thread.Sleep(300);
    }

    private static (int ExitCode, string Output) Run(string executable, params string[] arguments)
    {
        var info = new ProcessStartInfo(executable)
        {
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            CreateNoWindow = true
        };
        foreach (var argument in arguments) info.ArgumentList.Add(argument);

        using var process = Process.Start(info)
                            ?? throw new InvalidOperationException($"Could not start {executable}.");
        var output = process.StandardOutput.ReadToEnd() + process.StandardError.ReadToEnd();
        process.WaitForExit(15_000);
        return (process.HasExited ? process.ExitCode : -1, output.Trim());
    }

    private static void TryDelete(string path)
    {
        try
        {
            if (Directory.Exists(path)) Directory.Delete(path, recursive: true);
            else if (File.Exists(path)) File.Delete(path);
        }
        catch
        {
            // Uninstall is best-effort; the app can retry on the next run.
        }
    }
}
