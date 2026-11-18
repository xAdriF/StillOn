# Compatibility and limitations

StillOn is honest by design: when a configuration cannot do what the user asked,
the app says so instead of showing a green light.

## Supported

| Area | Support |
|---|---|
| macOS | 14.0 Sonoma or later |
| Architecture | Universal: arm64 and x86_64 |
| Macs | Any Mac. Laptops additionally support closed-lid protection if macOS exposes `SleepDisabled`. |
| Displays | Single or multiple, built-in or external |
| Power | AC and battery, with configurable floors and warnings |
| Appearance | Light, Dark, System; Reduce Transparency compatible |
| Agents | Claude Code, Codex CLI, Gemini CLI, OpenCode, unlimited custom CLI agents |
| Windows | Windows 10 22H2 or Windows 11, x64; see [windows/README.md](../windows/README.md) |

## Windows notes

- Idle sleep is blocked with `SetThreadExecutionState`, which is unprivileged.
- Closed-lid protection changes the active power scheme's lid action and needs
  administrator approval once. The helper service restores it after a crash,
  lease timeout, reboot, or uninstall.
- Modern Standby laptops may still enter connected standby if firmware ignores
  the lid action. Verify on the target machine.
- Windows does not expose a reliable physical lid sensor to desktop apps; the UI
  shows the configured action, not whether the lid is currently closed.
- The Windows build is unsigned; SmartScreen may ask for confirmation.

## Closed-lid protection matrix

The app computes capability at runtime rather than from a hard-coded list.

| Condition | Result |
|---|---|
| `pmset -g` readable and helper ready | **Active** once `SleepDisabled` is verified |
| `pmset -g` readable, no helper installed | **Limited Support**; setup offered in Settings ▸ Power |
| Helper installed but launchd cannot start it | **Attention Required** with a reinstall action |
| macOS does not report the setting | **Unsupported**; idle-sleep protection remains available |
| `SleepDisabled` already owned by another tool | Not stolen; restored to its previous value; warning shown |

Hardware notes:

- **Apple silicon** (M1–M4 tested on M4): `SleepDisabled` prevents clamshell
  sleep. Expect battery drain and thermal throttling under sustained load. StillOn
  caps sessions and monitors thermal pressure.
- **Intel MacBooks**: the same setting exists and behaves the same way; the app
  ships an `x86_64` slice. Not runtime-tested in this project.
- **Desktops**: no lid; idle-sleep protection still works, closed-lid UI is
  reported as not applicable/unavailable.
- **Headless or clamshell with external display**: macOS may already allow
  operation; StillOn does not depend on it.

## Power and thermal limitations

- Keeping a closed MacBook awake is a **thermal risk** if it is inside a bag,
  on a blanket, or in direct sun. StillOn cannot detect ventilation.
- The battery floor is a courtesy, not a guarantee: a task can finish faster than
  the floor is reached, or the machine can shut down at 0 %.
- `ProcessInfo.thermalState` is coarse. `.serious` produces a warning, `.critical`
  stops protection. macOS may throttle long before that.
- Low Power Mode reduces performance; StillOn warns but does not disable it.

## Agent integration limitations

Agent detection is **informational**: StillOn lists what is running, but it
never turns protection on or off by itself.

| Provider | Start/end precision | How |
|---|---|---|
| Claude Code | Exact (hook events) | `~/.claude/settings.json` |
| Codex CLI | Completion event where configured | `~/.codex/config.toml` `notify` |
| OpenCode | Exact (plugin) | `~/.config/opencode/plugins/stillon.ts` |
| Gemini CLI | Estimated (process + CPU) | libproc |
| GitHub Copilot CLI | Estimated (process + CPU) | libproc |
| Cursor CLI | Estimated (process + CPU) | libproc |
| Aider | Estimated (process + CPU) | libproc |
| Qwen Code | Estimated (process + CPU) | libproc |
| Amazon Q Developer | Estimated (process + CPU) | libproc |
| Goose | Estimated (process + CPU) | libproc |
| Amp | Estimated (process + CPU) | libproc |
| Crush | Estimated (process + CPU) | libproc |
| Factory Droid | Estimated (process + CPU) | libproc |
| Custom | Estimated (process + CPU) | libproc |

- A long-running single tool call may show no hook event for minutes; StillOn
  keeps `running` while the process is alive and CPU is sustained above ~8 %
  (smoothed). This only affects the displayed state.
- If an agent dies without emitting `SessionEnd`, its hook session is treated as
  stale after three minutes without a live process.
- Agents that mostly wait on the network can sit below that threshold. For those,
  use Manual mode or a Timer: StillOn never claims verified activity without a
  hook.
- A process that is open but idle is reported as **idle**, not running.
- If an agent is running inside a container or over SSH from another user
  account, its processes are not visible; state is `Unknown`.
- Hook installation edits user configuration files. Backups are written and
  existing entries are preserved; the app never overwrites an existing Codex
  `notify` key.

## Known limitations

1. **No per-app closed-lid permission exists.** The setting is system-wide and
   requires root; that is a macOS constraint.
2. **`SMAppService` needs a real code signature.** An ad-hoc development build
   falls back to installing the bundled helper with one administrator
   authorization. Production builds should be signed with a Developer ID.
3. **Mac App Store distribution is not possible**: sandboxing prevents process
   inspection and privileged helpers are not permitted.
4. **No auto-update.** Distribution is a signed `.app` (or your own packaging).
5. **English and Spanish** ship in 1.0. The `Localizable.xcstrings` catalog is ready for additional languages.
6. Notifications require user permission; if denied, everything else still works.

## Version-specific notes

| macOS | Notes |
|---|---|
| 14 Sonoma | Minimum. `@Observable`, `SMAppService.daemon`, `NSHostingController.sizingOptions`. |
| 15 Sequoia | Same APIs; notifications and appearance verified. |
| 26 (tested) | All APIs used remain available; `pmset` still exposes `SleepDisabled`. |
| 13 Ventura | Not supported by this build (Observation framework missing). |
