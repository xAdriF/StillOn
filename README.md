# StillOn

**Close your laptop. Keep your AI working.**

StillOn is a native menu bar app for **macOS** that keeps AI coding agents running when you close your laptop’s lid — and restores normal sleep the moment the work is done. The Windows version is maintained in a separate repository.

[![Download StillOn](https://img.shields.io/badge/Download-macOS-2ea44f?style=for-the-badge&logo=github&logoColor=white)](https://github.com/xAdriF/StillOn/releases/latest)
[![CI](https://github.com/xAdriF/StillOn/actions/workflows/ci.yml/badge.svg)](https://github.com/xAdriF/StillOn/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)

<table>
  <tr>
    <td><img src="Docs/images/popover-active-light.png" width="330" alt="StillOn keeping a Mac awake while Claude Code runs"></td>
    <td><img src="Docs/images/popover-active-dark.png" width="330" alt="StillOn in Dark Mode"></td>
  </tr>
</table>

---

## Download

### macOS

1. Download the latest `.dmg` from [Releases](https://github.com/xAdriF/StillOn/releases/latest).
2. Open the DMG and drag **StillOn** into **Applications**.
3. Launch it. On the first run, onboarding explains the two modes and asks for the permissions it needs.

The current releases are **ad-hoc signed**. macOS may block the first launch with “Apple could not verify StillOn”; open **System Settings ▸ Privacy & Security**, click **Open Anyway**, then confirm.

Requires **macOS 14 Sonoma** or later (Apple silicon or Intel).

## What it does

- **Shows the agent that is working right now** — Claude Code, Codex CLI, Gemini CLI, OpenCode, GitHub Copilot CLI, Cursor CLI, Aider, Qwen Code, Amazon Q, Goose, Amp, Crush, Factory Droid, or any custom CLI. Idle and closed agents stay out of the way.
- **Protects on demand** — one switch blocks idle sleep with a standard IOKit assertion and, when you install the one-time helper, holds the documented closed-lid setting so closing the lid does not suspend the machine.
- **Timers** — 15 minutes to 24 hours, or no limit, with a live countdown.
- **Turns off when your agents finish (optional)** — once every agent that was working stops, StillOn waits a few minutes and restores normal sleep. Off by default; agents never turn protection on.
- **Shortcuts and the terminal** — Shortcuts actions (*Keep Mac Awake*, *Allow Mac to Sleep*, *Is StillOn On?*) and `StillOn --on 2h`, `--off`, `--status`.
- **Verifies instead of assuming** — the `Active` state appears only after StillOn reads the power state back from the system. If only idle sleep can be prevented, the app says **Limited Support**, not “Active”.
- **Restores everything** — every change is journaled before it is applied. Protection is released when the task ends, when the app quits, when the battery reaches your floor, when macOS reports critical thermal pressure, or when the helper notices the app has disappeared.
- **Speaks your language** — English and Spanish, following the system by default, with a switch in **Settings ▸ General**.
- **Is invisible** — no Dock icon or taskbar button, no window at launch, no account, no network code, no telemetry.
- **Stays idle** — with the popover closed there is no process scanning, no safety loop, and no battery polling (unless *Turn off when my agents finish* is on, which checks every 15 seconds while protection is on). Measured at **0.0 % CPU** and **38 MB** resident; views are built on demand when you open it (~60 ms).

## What it deliberately does not do

- It does not use private APIs, kernel extensions, or patches to power management.
- It does not claim closed-lid support on hardware or OS versions where the documented setting is unavailable.
- It does not read prompts, code, transcripts, or project files. See [Privacy](Docs/PRIVACY.md).
- It cannot keep a Mac awake with the lid closed **without** administrator approval for the helper. That is an operating-system rule, not an app limitation.

---

## Screenshots

| Idle | Timer running | Power settings |
|---|---|---|
| <img src="Docs/images/popover-idle-light.png" width="280" alt="StillOn idle"> | <img src="Docs/images/popover-timer-light.png" width="280" alt="StillOn with a 45 minute timer"> | <img src="Docs/images/settings-power.png" width="360" alt="StillOn power settings"> |

| Agent integrations | About |
|---|---|
| <img src="Docs/images/settings-agents.png" width="460" alt="StillOn agent integrations"> | <img src="Docs/images/settings-about.png" width="460" alt="StillOn about and diagnostics"> |

## Requirements

- **macOS 14 Sonoma** or later.
- A laptop with a battery; desktops simply never had a lid.
- Administrator approval **once**, only if you want closed-lid protection.
- Xcode 16+ to build from source.

## Build from source

### macOS

```bash
git clone https://github.com/xAdriF/StillOn.git
cd StillOn
open StillOn.xcodeproj      # then ⌘R
```

Or from the terminal:

```bash
Tools/build.sh release      # universal Release build
open build.noindex/Build/Products/Release/StillOn.app
```

Tests:

```bash
xcodebuild -scheme StillOn -destination 'platform=macOS' test
```

The macOS product is a single `StillOn.app`. Copy it to `/Applications` for normal use. Signing, notarization, and release packaging are covered in [Distribution](Docs/DISTRIBUTION.md).

## Using StillOn

1. Launch the app. It appears in the menu bar and shows onboarding on first run.
2. Connect your agent (optional but recommended): **Settings ▸ Agents ▸ Install hook** for Claude Code or Codex CLI.
3. Turn on **Keep Mac Awake** whenever you want protection, or pick a **timer** (15 minutes to 24 hours, or a custom length).
4. To survive a closed lid, open **Settings ▸ Power ▸ Install closed-lid support** once and approve the administrator prompt.
5. Close the lid. Protection stays until you turn it off, the timer ends, or a safety limit (battery floor, thermal pressure, maximum session) stops it.

The popover shows only the agent executing a task at that moment, with its state and duration, or a quiet “no agent is working” row. Agents **never start protection**. If you turn on **Settings ▸ Agents ▸ Turn off when my agents finish**, protection ends a few minutes (1–30, your choice) after every agent that was working has stopped. It only arms after it has seen an agent work, so turning protection on before starting a task is safe.

## How closed-lid protection works

```text
IOPMAssertion (unprivileged)      pmset SleepDisabled (root)
        │                                  │
        ├── prevents idle sleep            ├── prevents clamshell sleep
        ├── never survives lid close       ├── requires administrator approval
        └── always available               └── verified by reading pmset back
```

StillOn uses the first for every protection session, and the second only when you have installed the helper. Without the helper the app reports **Limited Support** and explicitly says that closing the lid will still sleep the Mac.

The full research — sleep vs display sleep vs clamshell mode, what `caffeinate` can and cannot do, and which official mechanisms exist — is in [Technical feasibility](Docs/TECHNICAL_FEASIBILITY.md).

## Safety

- Battery floor (default 20 %), optional “require power adapter”, and an optional maximum session length.
- Stops on `ProcessInfo.thermalState == .critical`; warns on `.serious`.
- Never touches thermal management, fan control, or kernel settings.
- Warns that a working MacBook must never be left inside a bag or closed compartment.
- The helper restores the previous `SleepDisabled` value if the app crashes or is force-quit (90-second lease), and the next launch repairs a stale journal.

See [Security](Docs/SECURITY.md) and [Privacy](Docs/PRIVACY.md).

## Why macOS 14

- The app uses the Observation framework (`@Observable`), introduced in macOS 14.
- `SMAppService.daemon` — the modern privileged-helper API — requires macOS 13; the fallback helper path works there too.
- macOS 14 still supports every Intel Mac that runs Sonoma, so a universal binary remains meaningful.
- Older systems lack the modern helper registration path and the SwiftUI APIs used by the popover; supporting them would mean a different, less safe architecture for no user benefit.

## Architecture

```text
StillOn/                  native macOS app (SwiftUI + AppKit)
├── App/              entry point, AppDelegate, AppState (composition root)
├── Core/             domain models, command runner, app info
├── PowerManagement/  IOKit assertions, pmset probe, helper client, PowerManager
├── AgentDetection/   process scanner, hook store, activity resolver, AgentMonitor
├── Providers/        declarative agent descriptors + hook installers
├── Automation/       the only component allowed to engage protection
├── Safety/           pure safety policy + SafetyManager
├── MenuBar/          NSStatusItem, popover, windows, icon factory
├── Views/            SwiftUI popover, settings, onboarding, design system
├── Persistence/      UserDefaults settings, crash-recovery journal
├── Notifications/    local notifications, launch at login
├── Diagnostics/      bounded in-memory log, CLI diagnostics, debug tools
├── Resources/        asset catalog + Localizable.xcstrings (ES/EN)
└── Design/brand/     original artwork (icon, wordmark, menu bar symbol)
StillOnHelper/        privileged LaunchDaemon (XPC, one allow-listed setting)
StillOnTests/         80 macOS unit tests
```

The `Active` state is a consequence of verified mechanisms, never an intention. Details in [Architecture](Docs/ARCHITECTURE.md).

## Tests

```bash
xcodebuild -scheme StillOn -destination 'platform=macOS' test
# Executed 80 tests, with 0 failures
```

Covered: safety policy, agent state resolver, process classification, `pmset` parsing, hook event mapping, `settings.json` merge/uninstall semantics, settings persistence, duration formatting, and capability semantics.

The physical lid-close protocol and the heartbeat verifier live in [Testing](Docs/TESTING.md) and `Tools/`.

```bash
Tools/heartbeat.sh 1800 ~/Desktop/stillon-heartbeat.log   # close the lid
Tools/verify_heartbeat.sh ~/Desktop/stillon-heartbeat.log # open it, then run
```

## Verified on real hardware

| Item | Value |
|---|---|
| Hardware | MacBook Air (Mac16,12), Apple M4, 16 GB |
| macOS | 26.6.2 (build 25G83) |
| Xcode | 26.0.1 (17A400) |
| Build | Universal (`arm64` + `x86_64`), 6.5 MB |

Verified by running the app and inspecting the system:

- `IOPMAssertionCreateWithName` succeeds for `PreventUserIdleSystemSleep`, `PreventUserIdleDisplaySleep`, `PreventSystemSleep`, `InternalPreventDisplaySleep`, and `NetworkClientActive`.
- `pmset` on this OS exposes `disablesleep` / `SleepDisabled`; `pmset -g` prints `SleepDisabled 1` when enabled and omits the key when disabled.
- `AppleClamshellState` and `AppleClamshellCausesSleep` are readable from `IOPMrootDomain` without privileges, so lid state is detectable.
- Turning the switch on holds `SleepDisabled=1` and an idle-sleep assertion; turning it off restores both.
- The privileged helper was installed and verified end-to-end: `--setup closed-lid` applied `SleepDisabled=1`, confirmed it through `pmset -g`, then restored `0`.
- Rapid toggling is serialized: a burst of 50+ on/off requests ends in the last requested state with no stuck operation.
- The hook entry point writes only `{agent, event, session, timestamp}`; a test prompt containing `TOP-SECRET-PROMPT` produced a file that did not contain that string.
- 80 unit tests pass, stable across repeated runs.
- The app quits cleanly, releases its assertion, and restores the sleep setting.
- Both languages render correctly, including the generated light-on-dark wordmark.
- The icon and wordmark are processed into the macOS icon grid by `Tools/make_logo_assets.swift`; the menu bar glyph is a monochrome template derived from the same infinity mark.

Not verifiable in this environment (documented, not simulated):

- **Physically closing the lid** — the setting and the automation are verified, but only a real lid close proves the whole chain. The reproducible protocol is in [Testing](Docs/TESTING.md).
- **Notarization / Developer ID signing** — requires an Apple Developer account (the published build is ad-hoc signed).
- **Intel hardware runtime** — the `x86_64` slice compiles and links, but was not run on an Intel Mac.

## Diagnostics and headless setup

```bash
/Applications/StillOn.app/Contents/MacOS/StillOn --diagnostics
```

Prints the macOS version, `SleepDisabled`, helper state, journal, lid state, detected agents with PIDs, and the code-signing status. **Settings ▸ About** shows the same information plus a local event log you can copy.

```bash
# install the documented agent hooks (no admin rights)
/Applications/StillOn.app/Contents/MacOS/StillOn --setup hooks

# install the helper, prove SleepDisabled works, then restore it
/Applications/StillOn.app/Contents/MacOS/StillOn --setup closed-lid

# register StillOn as a login item
/Applications/StillOn.app/Contents/MacOS/StillOn --setup login-item

# recovery: force SleepDisabled back to 0 without a password prompt
/Applications/StillOn.app/Contents/MacOS/StillOn --setup restore-sleep

# everything
/Applications/StillOn.app/Contents/MacOS/StillOn --setup all
```

### Control from the terminal and Shortcuts

```bash
# keep this Mac awake until --off (launches StillOn in the background if needed)
/Applications/StillOn.app/Contents/MacOS/StillOn --on

# for a set time: 90, 90m, 2h or 1h30m (up to 24 h)
/Applications/StillOn.app/Contents/MacOS/StillOn --on 2h

# restore normal sleep
/Applications/StillOn.app/Contents/MacOS/StillOn --off

# exit status 0 when on, 1 when off, 2 on an error
/Applications/StillOn.app/Contents/MacOS/StillOn --status
```

The same switch goes through the same safety limits as the popover. In the Shortcuts app, search for StillOn to find *Keep Mac Awake* (with optional minutes), *Allow Mac to Sleep* and *Is StillOn On?*. A handy alias:

```bash
alias stillon=/Applications/StillOn.app/Contents/MacOS/StillOn
```

## Troubleshooting

**The app appears twice in Launchpad.** Xcode registers every build with LaunchServices. Run `Tools/unregister-builds.sh` to keep only `/Applications/StillOn.app` in the index; the project’s build script does this automatically for its own products.

**macOS says the app is damaged or cannot be verified.** The release is not notarized yet. Open **System Settings ▸ Privacy & Security** and click **Open Anyway**, or right-click the app and choose **Open**. Do not disable Gatekeeper globally.

**Closed-lid protection shows Limited Support.** Install the helper from **Settings ▸ Power**. Without administrator approval macOS will still sleep when the lid closes.

## Uninstall

**Settings ▸ About ▸ Reset**, or:

```bash
Tools/uninstall.sh /Applications/StillOn.app
```

This restores normal sleep behaviour, removes the launch daemon and helper binary, deletes preferences and the app. Agent hooks are left in place so you can remove them deliberately from **Settings ▸ Agents**.

## Contributing

Bug reports, feature ideas, and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request. Security issues should follow [SECURITY.md](SECURITY.md).

## Documentation

- [Technical feasibility](Docs/TECHNICAL_FEASIBILITY.md)
- [Architecture](Docs/ARCHITECTURE.md)
- [Compatibility & limitations](Docs/COMPATIBILITY.md)
- [Testing & physical protocol](Docs/TESTING.md)
- [Security](Docs/SECURITY.md)
- [Privacy](Docs/PRIVACY.md)
- [Distribution, signing & notarization](Docs/DISTRIBUTION.md)

## Author

StillOn was created by **Adrián Fernández Murias**.

## License

MIT — see [LICENSE](LICENSE). The macOS app has no third-party dependencies and is built on Apple frameworks (SwiftUI, AppKit, IOKit, ServiceManagement, UserNotifications, Security); SF Symbols are used under Apple’s SF Symbols license.

StillOn is an independent project and is not affiliated with Anthropic, OpenAI, Google, GitHub, or any agent vendor. Product names are used only to describe compatibility.

---

*StillOn — Close your laptop. Keep your AI working.*
