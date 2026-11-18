using System.Text.Json;
using System.Text.Json.Nodes;

namespace StillOn.Infrastructure;

public static class ClaudeHookInstaller
{
    private static readonly string[] ToolEvents = ["PreToolUse", "PostToolUse"];
    private static readonly string[] LifecycleEvents =
        ["SessionStart", "UserPromptSubmit", "Notification", "Stop", "SubagentStop", "SessionEnd"];

    public static string SettingsPath { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".claude", "settings.json");

    public static bool IsInstalled()
    {
        try
        {
            return File.Exists(SettingsPath)
                   && File.ReadAllText(SettingsPath).Contains("--hook claude", StringComparison.Ordinal);
        }
        catch
        {
            return false;
        }
    }

    public static void Install()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(SettingsPath)!);

        JsonObject root = new();
        if (File.Exists(SettingsPath))
        {
            var text = File.ReadAllText(SettingsPath);
            if (!string.IsNullOrWhiteSpace(text))
            {
                root = JsonNode.Parse(text) as JsonObject
                       ?? throw new InvalidOperationException("Claude Code's settings file is not valid JSON.");
            }

            var backup = SettingsPath + ".stillon-backup";
            if (!File.Exists(backup)) File.Copy(SettingsPath, backup);
        }

        var hooks = root["hooks"] as JsonObject ?? new JsonObject();
        foreach (var key in hooks.Select(pair => pair.Key).ToList())
        {
            if (hooks[key] is not JsonArray matchers) continue;
            for (var index = matchers.Count - 1; index >= 0; index--)
            {
                if (matchers[index] is JsonObject matcher
                    && matcher["hooks"] is JsonArray entries
                    && entries.Any(entry => entry?["command"]?.ToString().Contains("--hook claude") == true))
                {
                    matchers.RemoveAt(index);
                }
            }
            if (matchers.Count == 0) hooks.Remove(key);
        }

        foreach (var eventName in ToolEvents.Concat(LifecycleEvents))
        {
            var entry = new JsonObject
            {
                ["type"] = "command",
                ["command"] = $"\"{AppPaths.Executable}\" --hook claude {eventName}",
                ["timeout"] = 5
            };
            var matcher = new JsonObject { ["hooks"] = new JsonArray(entry) };
            if (ToolEvents.Contains(eventName)) matcher["matcher"] = "";

            if (hooks[eventName] is not JsonArray list)
            {
                list = new JsonArray();
                hooks[eventName] = list;
            }
            list.Add(matcher);
        }

        root["hooks"] = hooks;
        File.WriteAllText(SettingsPath, root.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
    }

    public static void Uninstall()
    {
        try
        {
            if (!File.Exists(SettingsPath)) return;
            if (JsonNode.Parse(File.ReadAllText(SettingsPath)) is not JsonObject root) return;
            if (root["hooks"] is not JsonObject hooks) return;

            foreach (var key in hooks.Select(pair => pair.Key).ToList())
            {
                if (hooks[key] is not JsonArray matchers) continue;
                for (var index = matchers.Count - 1; index >= 0; index--)
                {
                    if (matchers[index] is JsonObject matcher
                        && matcher["hooks"] is JsonArray entries
                        && entries.Any(entry => entry?["command"]?.ToString().Contains("--hook claude") == true))
                    {
                        matchers.RemoveAt(index);
                    }
                }
                if (matchers.Count == 0) hooks.Remove(key);
            }

            if (hooks.Count == 0) root.Remove("hooks");
            File.WriteAllText(SettingsPath, root.ToJsonString(new JsonSerializerOptions { WriteIndented = true }));
        }
        catch
        {
            // Leave the user's file untouched if it cannot be parsed.
        }
    }
}

public static class CodexNotifyInstaller
{
    private const string MarkerStart = "# >>> StillOn >>>";
    private const string MarkerEnd = "# <<< StillOn <<<";

    public static string ConfigPath { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), ".codex", "config.toml");

    public static bool IsInstalled()
    {
        try { return File.Exists(ConfigPath) && File.ReadAllText(ConfigPath).Contains(MarkerStart); }
        catch { return false; }
    }

    public static bool Install()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(ConfigPath)!);
        var text = File.Exists(ConfigPath) ? File.ReadAllText(ConfigPath) : string.Empty;

        if (text.Split('\n').Any(line => line.TrimStart().StartsWith("notify", StringComparison.Ordinal)))
            return false;

        if (text.Contains(MarkerStart, StringComparison.Ordinal)) Uninstall();
        if (text.Length > 0 && !text.EndsWith('\n')) text += "\n";

        var executable = AppPaths.Executable.Replace("\\", "/");
        text += $"""
                 {MarkerStart}
                 notify = ['{executable}', '--hook', 'codex', 'agent-turn-complete']
                 {MarkerEnd}

                 """;
        File.WriteAllText(ConfigPath, text);
        return true;
    }

    public static void Uninstall()
    {
        try
        {
            if (!File.Exists(ConfigPath)) return;
            var lines = File.ReadAllLines(ConfigPath).ToList();
            var inside = false;
            lines.RemoveAll(line =>
            {
                if (line.Contains(MarkerStart, StringComparison.Ordinal)) { inside = true; return true; }
                if (line.Contains(MarkerEnd, StringComparison.Ordinal)) { inside = false; return true; }
                return inside;
            });
            File.WriteAllText(ConfigPath, string.Join(Environment.NewLine, lines));
        }
        catch
        {
            // Best effort.
        }
    }
}

public static class OpenCodePluginInstaller
{
    public static string PluginPath { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),
        ".config", "opencode", "plugins", "stillon.ts");

    public static bool IsInstalled()
    {
        try { return File.Exists(PluginPath) && File.ReadAllText(PluginPath).Contains("Managed by StillOn"); }
        catch { return false; }
    }

    public static void Install()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(PluginPath)!);
        File.WriteAllText(PluginPath, PluginSource);
    }

    public static void Uninstall()
    {
        try { File.Delete(PluginPath); } catch { }
    }

    private const string PluginSource = """
        // Managed by StillOn. Remove it from StillOn ▸ Settings ▸ Agents.
        import { Plugin } from "@opencode/plugin"
        import { mkdirSync, writeFileSync } from "node:fs"
        import { homedir } from "node:os"
        import { join } from "node:path"

        const EVENTS_DIR = join(process.env.LOCALAPPDATA || join(homedir(), "AppData", "Local"), "StillOn", "AgentEvents")
        const STATE_DIR = join(process.env.LOCALAPPDATA || join(homedir(), "AppData", "Local"), "StillOn", "State")

        function report(event: string, session: string): void {
          try {
            mkdirSync(EVENTS_DIR, { recursive: true })
            const safe = (session || "opencode").replace(/[^A-Za-z0-9_-]/g, "").slice(0, 64) || "opencode"
            const stamp = Date.now()
            writeFileSync(
              join(EVENTS_DIR, "opencode-" + safe + "-" + stamp + ".json"),
              JSON.stringify({ agent: "opencode", event, session: safe, timestamp: stamp }),
            )
          } catch {
            // Never disturb the agent if StillOn is not running.
          }
        }

        export default Plugin.define({
          id: "stillon",
          async setup(ctx) {
            try {
              mkdirSync(STATE_DIR, { recursive: true })
              writeFileSync(
                join(STATE_DIR, "opencode-plugin.json"),
                JSON.stringify({ loadedAt: Date.now(), appVersion: (ctx as any)?.app?.version ?? "unknown" }),
              )
            } catch {
              // Diagnostics only.
            }

            const controller = new AbortController()

            void (async () => {
              try {
                for await (const event of (ctx as any).event.subscribe({ signal: controller.signal })) {
                  const type = String((event as any)?.type ?? "")
                  const props: any = (event as any)?.properties ?? {}
                  const session = String(props.sessionID ?? props.info?.sessionID ?? props.info?.id ?? "opencode")
                  if (type.includes("permission")) report("Notification", session)
                  else if (type.includes("idle") || type.includes("error") || type.includes("deleted")) report("Stop", session)
                }
              } catch {
                // Older OpenCode builds may not expose the stream.
              }
            })()

            await (ctx as any).session.hook("prompt", (event: any) => {
              const session = String(event?.sessionID ?? "opencode")
              report("UserPromptSubmit", session)
              void (async () => {
                try {
                  await (ctx as any).session.wait({ sessionID: session })
                  report("Stop", session)
                } catch {
                  // The event stream above still reports the end.
                }
              })()
            })

            return () => controller.abort()
          },
        })
        """;

}
