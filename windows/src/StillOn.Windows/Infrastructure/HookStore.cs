using System.Text.Json;
using StillOn.Core.Models;

namespace StillOn.Infrastructure;

/// <summary>
/// Small JSON spool for agent hooks. It stores only agent, event, session and a
/// timestamp; prompt text, tool arguments, and file contents never reach disk.
/// </summary>
public sealed class HookStore
{
    private static readonly JsonSerializerOptions Json = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase
    };

    private sealed record HookEvent(string Agent, string Event, string Session, long Timestamp);

    public void Purge(TimeSpan olderThan)
    {
        try
        {
            if (!Directory.Exists(AppPaths.EventsDirectory)) return;
            var cutoff = DateTimeOffset.UtcNow - olderThan;
            foreach (var file in Directory.EnumerateFiles(AppPaths.EventsDirectory, "*.json"))
            {
                try
                {
                    if (File.GetLastWriteTimeUtc(file) < cutoff.UtcDateTime)
                        File.Delete(file);
                }
                catch
                {
                    // Another process may be writing it.
                }
            }
        }
        catch
        {
            // Housekeeping is best effort.
        }
    }

    public HookState Latest(string agentId)
    {
        try
        {
            if (!Directory.Exists(AppPaths.EventsDirectory)) return HookState.None;

            HookEvent? latest = null;
            foreach (var file in Directory.EnumerateFiles(AppPaths.EventsDirectory, "*.json"))
            {
                try
                {
                    HookEvent? item;
                    using (var stream = File.OpenRead(file))
                        item = JsonSerializer.Deserialize<HookEvent>(stream, Json);
                    if (item is null) continue;
                    if (!string.Equals(item.Agent, agentId, StringComparison.OrdinalIgnoreCase)) continue;
                    if (latest is null || item.Timestamp > latest.Timestamp) latest = item;
                }
                catch
                {
                    // Ignore a partially written event.
                }
            }

            if (latest is null) return HookState.None;

            var timestamp = DateTimeOffset.FromUnixTimeMilliseconds(latest.Timestamp);
            var signal = SignalFor(latest.Event);
            return new HookState(signal, timestamp, latest.Session);
        }
        catch
        {
            return HookState.None;
        }
    }

    public static int Write(string agent, string eventName, string? session)
    {
        if (string.IsNullOrWhiteSpace(agent) || string.IsNullOrWhiteSpace(eventName))
            return 2;

        AppPaths.EnsureEventsDirectory();
        var safeAgent = Sanitize(agent);
        var safeSession = Sanitize(string.IsNullOrWhiteSpace(session) ? "default" : session);
        var timestamp = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        var name = $"{safeAgent}-{safeSession}-{timestamp}.json";
        var payload = new HookEvent(agent, eventName, safeSession, timestamp);
        var path = Path.Combine(AppPaths.EventsDirectory, name);
        File.WriteAllText(path, JsonSerializer.Serialize(payload, Json));
        return 0;
    }

    private static HookSignal SignalFor(string eventName)
    {
        var value = eventName.Trim().ToLowerInvariant();
        if (value is "stop" or "subagentstop" or "sessionend" or "agent-turn-complete" or "finished")
            return HookSignal.Finished;

        if (value is "sessionstart" or "userpromptsubmit" or "pretooluse" or "posttooluse"
            or "notification" or "precompact" or "running" or "started")
            return HookSignal.Running;

        return HookSignal.None;
    }

    private static string Sanitize(string value)
    {
        var cleaned = new string(value
            .Where(character => char.IsAsciiLetterOrDigit(character) || character is '-' or '_')
            .Take(64)
            .ToArray());
        return cleaned.Length == 0 ? "event" : cleaned;
    }
}
