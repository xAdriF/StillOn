using System.Diagnostics;
using System.IO.Pipes;
using System.Text;
using System.Text.Json;
using StillOn.Helper.Contracts;

namespace StillOn.Infrastructure;

/// <summary>
/// Client for the privileged helper. The helper owns the lid action and a
/// lease, so a crash cannot leave the PC unable to sleep forever.
/// </summary>
public sealed class HelperClient
{
    public async Task<HelperResponse> StatusAsync() =>
        await SendAsync(HelperCommands.Status);

    public async Task<HelperResponse> ApplyAsync(int leaseSeconds = HelperProtocol.DefaultLeaseSeconds) =>
        await SendAsync(HelperCommands.Apply, leaseSeconds);

    public async Task<HelperResponse> RenewAsync(int leaseSeconds = HelperProtocol.DefaultLeaseSeconds) =>
        await SendAsync(HelperCommands.Renew, leaseSeconds);

    public async Task<HelperResponse> RestoreAsync() =>
        await SendAsync(HelperCommands.Restore);

    public async Task<HelperResponse> InstallAsync()
    {
        if (!OperatingSystem.IsWindows())
            return HelperResponse.Failure("The privileged helper is Windows-only.");
        if (!File.Exists(AppPaths.BundledHelper))
            return HelperResponse.Failure("The helper executable is missing from this build.");

        var exit = await RunElevatedAsync(AppPaths.BundledHelper, "--install");
        if (exit != 0)
            return HelperResponse.Failure($"The helper installer exited with code {exit}.");

        for (var attempt = 0; attempt < 12; attempt++)
        {
            var status = await StatusAsync();
            if (status.Ok) return status;
            await Task.Delay(250);
        }
        return HelperResponse.Failure("The helper was installed but did not answer.");
    }

    public async Task<HelperResponse> UninstallAsync()
    {
        if (!OperatingSystem.IsWindows())
            return HelperResponse.Failure("The privileged helper is Windows-only.");
        if (!File.Exists(AppPaths.BundledHelper))
            return HelperResponse.Failure("The helper executable is missing from this build.");

        var exit = await RunElevatedAsync(AppPaths.BundledHelper, "--uninstall");
        return exit == 0
            ? new HelperResponse(true, Installed: false)
            : HelperResponse.Failure($"The helper uninstaller exited with code {exit}.");
    }

    private static async Task<int> RunElevatedAsync(string executable, string argument)
    {
        try
        {
            var info = new ProcessStartInfo(executable)
            {
                Arguments = argument,
                UseShellExecute = true,
                Verb = "runas",
                WindowStyle = ProcessWindowStyle.Hidden
            };
            using var process = Process.Start(info);
            if (process is null) return -1;
            await process.WaitForExitAsync();
            return process.ExitCode;
        }
        catch (Exception exception)
        {
            // Cancelling the UAC prompt lands here.
            Debug.WriteLine(exception);
            return -1;
        }
    }

    private async Task<HelperResponse> SendAsync(string command, int leaseSeconds = 0)
    {
        if (!OperatingSystem.IsWindows())
            return HelperResponse.Failure("The privileged helper is Windows-only.");

        string token;
        try
        {
            if (!File.Exists(AppPaths.HelperTokenFile))
                return HelperResponse.Failure("The helper is not installed.");
            token = File.ReadAllText(AppPaths.HelperTokenFile).Trim();
        }
        catch (Exception exception)
        {
            return HelperResponse.Failure(exception.Message);
        }

        try
        {
            using var cancel = new CancellationTokenSource(TimeSpan.FromSeconds(3));
            await using var pipe = new NamedPipeClientStream(
                ".", HelperProtocol.PipeName, PipeDirection.InOut, PipeOptions.Asynchronous);

            await pipe.ConnectAsync(2_000, cancel.Token);
            using var reader = new StreamReader(pipe, Encoding.UTF8);
            await using var writer = new StreamWriter(pipe, new UTF8Encoding(false)) { AutoFlush = true };

            var request = new HelperRequest(token, command, leaseSeconds);
            await writer.WriteLineAsync(JsonSerializer.Serialize(request, HelperProtocol.Json));
            var line = await reader.ReadLineAsync(cancel.Token);
            if (string.IsNullOrWhiteSpace(line))
                return HelperResponse.Failure("The helper returned an empty response.");

            return JsonSerializer.Deserialize<HelperResponse>(line, HelperProtocol.Json)
                   ?? HelperResponse.Failure("The helper returned an invalid response.");
        }
        catch (Exception exception)
        {
            return HelperResponse.Failure(exception.Message);
        }
    }
}
