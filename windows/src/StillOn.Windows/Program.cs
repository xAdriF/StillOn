using System;
using Avalonia;
using StillOn.Infrastructure;

namespace StillOn;

internal static class Program
{
    [STAThread]
    public static int Main(string[] args)
    {
        if (TryRunHook(args)) return 0;

        using var mutex = new Mutex(initiallyOwned: true, "StillOn.SingleInstance", out var created);
        if (!created) return 0;

        App.StartupArgs = args;
        BuildAvaloniaApp().StartWithClassicDesktopLifetime(args);
        return 0;
    }

    public static AppBuilder BuildAvaloniaApp()
        => AppBuilder.Configure<App>()
            .UsePlatformDetect()
            .WithInterFont()
            .LogToTrace();

    private static bool TryRunHook(string[] args)
    {
        var hookIndex = Array.FindIndex(args, argument =>
            string.Equals(argument, "--hook", StringComparison.OrdinalIgnoreCase));
        if (hookIndex < 0) return false;

        var agent = hookIndex + 1 < args.Length ? args[hookIndex + 1] : string.Empty;
        var eventName = hookIndex + 2 < args.Length ? args[hookIndex + 2] : string.Empty;
        var session = Environment.GetEnvironmentVariable("CLAUDE_SESSION_ID")
                      ?? Environment.GetEnvironmentVariable("OPENCODE_SESSION")
                      ?? "default";
        return HookStore.Write(agent, eventName, session) == 0;
    }
}
