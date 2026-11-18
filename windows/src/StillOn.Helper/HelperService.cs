using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using StillOn.Helper.Contracts;

namespace StillOn.Helper;

internal static class Program
{
    private static int Main(string[] args)
    {
        if (args.Contains("--install", StringComparer.OrdinalIgnoreCase))
            return Installer.Install();

        if (args.Contains("--uninstall", StringComparer.OrdinalIgnoreCase))
            return Installer.Uninstall();

        if (!OperatingSystem.IsWindows())
        {
            Console.Error.WriteLine("StillOn.Helper only runs on Windows.");
            return 2;
        }

        System.ServiceProcess.ServiceBase.Run(new HelperService());
        return 0;
    }
}

internal sealed class HelperService : System.ServiceProcess.ServiceBase
{
    private HelperEngine? _engine;

    public HelperService()
    {
        ServiceName = HelperProtocol.ServiceName;
        CanStop = true;
        CanShutdown = true;
        AutoLog = true;
    }

    protected override void OnStart(string[] args)
    {
        _engine = new HelperEngine();
        _engine.Start();
        HelperLog.Write("service started");
    }

    protected override void OnStop()
    {
        _engine?.Stop();
        _engine = null;
        HelperLog.Write("service stopped");
    }

    protected override void OnShutdown()
    {
        _engine?.Stop();
        _engine = null;
        base.OnShutdown();
    }
}

internal sealed class HelperEngine
{
    private readonly CancellationTokenSource _stop = new();
    private readonly object _gate = new();
    private DateTimeOffset _leaseUntil = DateTimeOffset.MinValue;
    private bool _applied;
    private byte[] _token = [];

    public void Start()
    {
        HelperPaths.EnsureProgramData();
        _token = LoadOrCreateToken();

        // A backup means a previous session ended without restoring the lid
        // action (crash, power loss, forced reboot). Restore it before serving.
        var stale = LidBackup.Read();
        if (stale is not null)
        {
            if (NativePower.TryWriteLidAction(stale.Ac, stale.Dc, out var error))
                HelperLog.Write($"restored stale backup AC={stale.Ac} DC={stale.Dc}");
            else
                HelperLog.Write($"could not restore stale backup: {error}");
            stale.Delete();
        }

        _ = Task.Run(() => PipeLoopAsync(_stop.Token));
        _ = Task.Run(() => WatchdogAsync(_stop.Token));
    }

    public void Stop()
    {
        _stop.Cancel();
        lock (_gate)
        {
            RestoreLocked("service stop");
        }
    }

    private async Task WatchdogAsync(CancellationToken cancellationToken)
    {
        while (!cancellationToken.IsCancellationRequested)
        {
            try
            {
                await Task.Delay(TimeSpan.FromSeconds(10), cancellationToken);
            }
            catch (OperationCanceledException)
            {
                return;
            }

            lock (_gate)
            {
                if (_applied && DateTimeOffset.UtcNow > _leaseUntil)
                {
                    HelperLog.Write("lease expired; restoring lid action");
                    RestoreLocked("lease expired");
                }
            }
        }
    }

    private async Task PipeLoopAsync(CancellationToken cancellationToken)
    {
        while (!cancellationToken.IsCancellationRequested)
        {
            try
            {
                await using var pipe = new System.IO.Pipes.NamedPipeServerStream(
                    HelperProtocol.PipeName,
                    System.IO.Pipes.PipeDirection.InOut,
                    1,
                    System.IO.Pipes.PipeTransmissionMode.Byte,
                    System.IO.Pipes.PipeOptions.Asynchronous);

                await pipe.WaitForConnectionAsync(cancellationToken);
                using var reader = new StreamReader(pipe, Encoding.UTF8);
                await using var writer = new StreamWriter(pipe, new UTF8Encoding(false)) { AutoFlush = true };

                var line = await reader.ReadLineAsync(cancellationToken);
                var response = Handle(line);
                await writer.WriteLineAsync(JsonSerializer.Serialize(response, HelperProtocol.Json));
            }
            catch (OperationCanceledException)
            {
                return;
            }
            catch (Exception exception)
            {
                HelperLog.Write($"pipe error: {exception.Message}");
                await Task.Delay(250, cancellationToken);
            }
        }
    }

    private HelperResponse Handle(string? line)
    {
        if (string.IsNullOrWhiteSpace(line) || line.Length > 8_192)
            return HelperResponse.Failure("invalid request");

        HelperRequest? request;
        try
        {
            request = JsonSerializer.Deserialize<HelperRequest>(line, HelperProtocol.Json);
        }
        catch
        {
            return HelperResponse.Failure("invalid json");
        }

        if (request is null || !TokenMatches(request.Token))
            return HelperResponse.Failure("unauthorized");

        lock (_gate)
        {
            return request.Command switch
            {
                HelperCommands.Apply => ApplyLocked(request.LeaseSeconds),
                HelperCommands.Restore => RestoreRequestLocked(),
                HelperCommands.Renew => RenewLocked(request.LeaseSeconds),
                HelperCommands.Status => StatusLocked(),
                _ => HelperResponse.Failure("unknown command")
            };
        }
    }

    private HelperResponse ApplyLocked(int leaseSeconds)
    {
        if (!NativePower.TryReadLidAction(out var ac, out var dc, out var error))
            return HelperResponse.Failure(error ?? "could not read the current lid action");

        if (_applied)
        {
            EnsureAppliedLocked();
            _leaseUntil = DateTimeOffset.UtcNow.AddSeconds(Math.Max(leaseSeconds, 30));
            return StatusLocked();
        }

        var backup = new LidBackup(ac, dc, DateTimeOffset.UtcNow);
        backup.Write();

        if (!NativePower.TryWriteLidAction(NativePower.LidDoNothing, NativePower.LidDoNothing, out error))
        {
            backup.Delete();
            return HelperResponse.Failure(error ?? "could not change the lid action");
        }

        if (!NativePower.TryReadLidAction(out var appliedAc, out var appliedDc, out error)
            || appliedAc != NativePower.LidDoNothing
            || appliedDc != NativePower.LidDoNothing)
        {
            NativePower.TryWriteLidAction(ac, dc, out _);
            backup.Delete();
            return HelperResponse.Failure(error ?? "the lid action did not change");
        }

        _applied = true;
        _leaseUntil = DateTimeOffset.UtcNow.AddSeconds(Math.Max(leaseSeconds, 30));
        HelperLog.Write($"lid action applied; original AC={ac} DC={dc}");
        return StatusLocked();
    }

    private HelperResponse RenewLocked(int leaseSeconds)
    {
        if (!_applied)
            return HelperResponse.Failure("protection is not applied");

        EnsureAppliedLocked();
        _leaseUntil = DateTimeOffset.UtcNow.AddSeconds(Math.Max(leaseSeconds, 30));
        return StatusLocked();
    }

    /// Re-asserts the setting if a third party or an OEM tool changed it while
    /// the session is running. The lease remains the single source of truth.
    private void EnsureAppliedLocked()
    {
        if (!NativePower.TryReadLidAction(out var ac, out var dc, out _)) return;
        if (ac == NativePower.LidDoNothing && dc == NativePower.LidDoNothing) return;
        if (NativePower.TryWriteLidAction(NativePower.LidDoNothing, NativePower.LidDoNothing, out var error))
            HelperLog.Write("lid action had changed; re-applied");
        else
            HelperLog.Write($"could not re-apply lid action: {error}");
    }

    private HelperResponse RestoreRequestLocked()
    {
        RestoreLocked("requested by the app");
        return StatusLocked();
    }

    private void RestoreLocked(string reason)
    {
        var backup = LidBackup.Read();
        if (backup is null)
        {
            _applied = false;
            return;
        }

        if (NativePower.TryWriteLidAction(backup.Ac, backup.Dc, out var error))
        {
            HelperLog.Write($"lid action restored ({reason}) AC={backup.Ac} DC={backup.Dc}");
            backup.Delete();
        }
        else
        {
            HelperLog.Write($"could not restore lid action: {error}");
        }

        _applied = false;
        _leaseUntil = DateTimeOffset.MinValue;
    }

    private HelperResponse StatusLocked()
    {
        var ok = NativePower.TryReadLidAction(out var ac, out var dc, out var error);
        var backup = LidBackup.Read();
        var remaining = _applied
            ? Math.Max(0, (int)(_leaseUntil - DateTimeOffset.UtcNow).TotalSeconds)
            : 0;

        return new HelperResponse(
            ok,
            ok ? null : error,
            Installed: true,
            Applied: _applied,
            LeaseSecondsRemaining: remaining,
            AcLid: ok ? (int)ac : null,
            DcLid: ok ? (int)dc : null,
            OriginalAcLid: backup is null ? null : (int)backup.Ac,
            OriginalDcLid: backup is null ? null : (int)backup.Dc);
    }

    private bool TokenMatches(string candidate)
    {
        if (string.IsNullOrEmpty(candidate) || _token.Length == 0) return false;
        var provided = Encoding.UTF8.GetBytes(candidate);
        return provided.Length == _token.Length
               && CryptographicOperations.FixedTimeEquals(provided, _token);
    }

    private static byte[] LoadOrCreateToken()
    {
        try
        {
            if (File.Exists(HelperPaths.TokenFile))
            {
                var text = File.ReadAllText(HelperPaths.TokenFile).Trim();
                if (text.Length >= 32) return Encoding.UTF8.GetBytes(text);
            }
        }
        catch (Exception exception)
        {
            HelperLog.Write($"could not read token: {exception.Message}");
        }

        var token = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
        File.WriteAllText(HelperPaths.TokenFile, token);
        HelperLog.Write("generated a new helper token");
        return Encoding.UTF8.GetBytes(token);
    }
}
