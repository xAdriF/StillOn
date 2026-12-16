<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Docs/images/wordmark-dark.png">
    <img src="Docs/images/wordmark-light.png" width="380" alt="StillOn">
  </picture>
</p>

<h3 align="center">Close your laptop. Keep your AI working.</h3>

<p align="center">
  A tiny, native menu bar app for macOS that keeps your Mac awake — even with the lid closed —
  while Claude Code, Codex and other coding agents work. Then it puts everything back.
</p>

<p align="center">
  <a href="https://github.com/xAdriF/StillOn/releases/latest"><img src="https://img.shields.io/badge/Download_for_macOS-2ea44f?style=for-the-badge&logo=apple&logoColor=white" alt="Download for macOS"></a>
</p>

<p align="center">
  <a href="https://github.com/xAdriF/StillOn/releases/latest"><img src="https://img.shields.io/github/v/release/xAdriF/StillOn?label=release&color=2ea44f" alt="Latest release"></a>
  <a href="https://github.com/xAdriF/StillOn/actions/workflows/ci.yml"><img src="https://github.com/xAdriF/StillOn/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Apple_silicon_%2B_Intel-universal-555555" alt="Universal">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
</p>

<p align="center">
  <img src="Docs/images/popover-active-light.png" width="360" alt="StillOn keeping a Mac awake while Claude Code runs">
  &nbsp;
  <img src="Docs/images/popover-active-dark.png" width="360" alt="StillOn in Dark Mode">
</p>

---

## Why StillOn?

You start a long task with your AI agent, close the laptop to leave… and macOS puts it to sleep. The task stops halfway.

StillOn fixes exactly that, and nothing more:

<table>
  <tr>
    <td width="33%" valign="top">
      <h4>💤 Close the lid</h4>
      Your Mac keeps working with the lid closed, using the setting macOS documents for it. No hacks, no kernel extensions.
    </td>
    <td width="33%" valign="top">
      <h4>🤖 See who is working</h4>
      The popover shows the agent working right now, how long it has been running and whether that is confirmed or estimated.
    </td>
    <td width="33%" valign="top">
      <h4>↩️ Back to normal</h4>
      Turn it off, let a timer end, or let StillOn notice your agents finished. Normal sleep comes back every time.
    </td>
  </tr>
</table>

## Features

| | |
|---|---|
| 🔌 **One switch** | Blocks idle sleep instantly and, with the one-time helper, keeps the Mac awake with the lid closed. |
| ⏱️ **Timers** | 15 minutes to 24 hours, or a custom length, with a live countdown. |
| 🏁 **Turn off when agents finish** | Optional. Once every agent that was working stops, StillOn waits a few minutes and restores normal sleep. |
| ⌨️ **Terminal & Shortcuts** | `StillOn --on 2h`, `--off`, `--status`, plus Shortcuts actions and Siri phrases. |
| ✅ **Verified, not assumed** | It only says **Active** after reading the power setting back from the system. If the lid can't be covered, it says **Limited Support**. |
| 🛟 **Always restores** | Every change is journaled first. Turning off, a crash, a force-quit, low battery or overheating all bring normal sleep back. |
| 🔋 **Safety limits** | Battery floor, optional "power adapter only", maximum session length and thermal checks. |
| 🪶 **Featherweight** | No Dock icon, no window at launch. With the popover closed: **0.0 % CPU**, about **38 MB** of memory. |
| 🔒 **Private** | No network code, no accounts, no analytics. It never reads your prompts, code or transcripts. |
| 🌍 **English & Spanish** | Follows your system language, or pick one in Settings. |

## Works with your agents

| Agent | How StillOn knows it is working |
|---|---|
| **Claude Code** | ✅ Hooks — exact start and end of each task |
| **Codex CLI** | ✅ `notify` hook — exact end of each turn |
| **OpenCode** | ✅ Plugin — exact start and end of each turn |
| Gemini CLI · GitHub Copilot CLI · Cursor CLI · Aider · Qwen Code · Amazon Q · Goose · Amp · Crush · Factory Droid | 📈 Process activity (estimated) |
| **Any other CLI** | 📈 Add it by executable name in **Settings ▸ Agents** |

Hooks are optional and installed with one click. They only report *when* a task starts and ends — never what it contains.

## Install

1. Download **StillOn-x.y.z.dmg** from the [latest release](https://github.com/xAdriF/StillOn/releases/latest).
2. Open it and drag **StillOn** into **Applications**.
3. Open StillOn. It lives in the menu bar and shows a short welcome the first time.

> [!NOTE]
> StillOn is not notarized by Apple yet, so the first launch may say *"Apple could not verify StillOn"*. Open **System Settings ▸ Privacy & Security**, click **Open Anyway**, and confirm. You only need to do this once.

**Requirements:** macOS 14 Sonoma or later · Apple silicon or Intel · a MacBook (that's where the lid is).

## Quick start

1. **Connect your agent** *(recommended)* — **Settings ▸ Agents ▸ Install hook** for Claude Code, Codex CLI or OpenCode.
2. **Allow closed-lid mode** *(once)* — **Settings ▸ Power ▸ Install closed-lid support** and approve the administrator prompt.
3. **Turn on _Keep Mac Awake_** — or pick a timer.
4. **Close the lid** and walk away. ☕

Protection stays on until you turn it off, the timer ends, your agents finish (if you enabled it), or a safety limit kicks in.

## Terminal & Shortcuts

```bash
alias stillon=/Applications/StillOn.app/Contents/MacOS/StillOn

stillon --on          # keep awake until you turn it off
stillon --on 2h       # or for a while: 90, 90m, 2h, 1h30m (up to 24 h)
stillon --status      # exit status: 0 on · 1 off · 2 error
stillon --off         # back to normal sleep
```

StillOn opens in the background if it isn't running, and the same safety limits as the switch apply.

In the **Shortcuts** app, search for StillOn: **Keep Mac Awake** (with optional minutes), **Allow Mac to Sleep** and **Is StillOn On?**. You can also ask Siri to *"Turn on StillOn"*.

Keep the Mac awake exactly as long as a command runs:

```bash
stillon --on && npm run long-task; stillon --off
```

## How it works

```mermaid
flowchart LR
    A["You turn on<br/>Keep Mac Awake"] --> B["IOKit assertion<br/>blocks idle sleep"]
    A --> C["Helper sets<br/>SleepDisabled = 1"]
    B --> D{"Read back<br/>from macOS"}
    C --> D
    D -->|both verified| E["✅ Active<br/>lid can close"]
    D -->|only idle sleep| F["⚠️ Limited Support"]
    E --> G["Off · timer · agents finish<br/>· battery · heat · crash"]
    G --> H["↩️ Previous setting restored"]
```

macOS has two separate kinds of sleep. **Idle sleep** can be blocked by any app with a standard power assertion. **Closing the lid** is different: only the documented `SleepDisabled` power setting prevents it, and changing it needs administrator approval. StillOn installs a minimal helper that can change that one setting and nothing else, verifies the result, and puts the previous value back when the work is done.

The full research — `caffeinate`, clamshell mode, and what each mechanism can and cannot do — is in [Technical feasibility](Docs/TECHNICAL_FEASIBILITY.md).

## Safety & privacy

- 🔋 Stops at your battery floor (20 % by default), and can require the power adapter.
- 🌡️ Stops when macOS reports critical thermal pressure, and warns before that.
- 🎒 Reminds you never to leave a working MacBook inside a bag or closed compartment.
- 🛟 If StillOn crashes or is force-quit, the helper restores the previous setting within 90 seconds.
- 🔐 The helper exposes exactly one operation: `pmset disablesleep`.
- 🙈 Only process names, CPU counters and hook *events* are observed. Hook payloads are discarded; just `{agent, event, session, time}` is kept.
- 📵 No network code at all — no analytics, telemetry or accounts.

Details in [Security](Docs/SECURITY.md) and [Privacy](Docs/PRIVACY.md).

## Screenshots

<table>
  <tr>
    <th>Idle</th>
    <th>Timer running</th>
  </tr>
  <tr>
    <td><img src="Docs/images/popover-idle-light.png" width="340" alt="StillOn idle"></td>
    <td><img src="Docs/images/popover-timer-light.png" width="340" alt="StillOn with a 45 minute timer"></td>
  </tr>
  <tr>
    <th>Agents</th>
    <th>Power</th>
  </tr>
  <tr>
    <td><img src="Docs/images/settings-agents.png" width="420" alt="StillOn agent integrations"></td>
    <td><img src="Docs/images/settings-power.png" width="420" alt="StillOn power settings"></td>
  </tr>
</table>

## FAQ

<details>
<summary><b>Why does it ask for an administrator password?</b></summary>
<br>
Only for closed-lid mode, and only once. macOS reserves the setting that keeps a Mac awake with the lid closed for administrators. Without the helper, StillOn still blocks idle sleep and clearly says the lid will sleep the Mac.
</details>

<details>
<summary><b>Will it drain my battery?</b></summary>
<br>
A Mac that stays awake uses more power, so StillOn stops at your battery floor and can be set to work only on the power adapter. With protection off and the popover closed, it doesn't scan or poll anything.
</details>

<details>
<summary><b>Does it read my code or prompts?</b></summary>
<br>
No. It looks at process names and CPU counters. If you install hooks, it only learns that a task started or ended. There is no network code, so nothing can leave your Mac.
</details>

<details>
<summary><b>Will my agent turn StillOn on by itself?</b></summary>
<br>
Never. You decide when protection starts. Agents can only end it, and only if you enable <i>Turn off when my agents finish</i>.
</details>

<details>
<summary><b>macOS says the app can't be verified or is damaged.</b></summary>
<br>
The release is not notarized yet. Open <b>System Settings ▸ Privacy & Security</b> and click <b>Open Anyway</b>, or right-click the app and choose <b>Open</b>. Please don't disable Gatekeeper globally.
</details>

<details>
<summary><b>How do I uninstall it?</b></summary>
<br>
<b>Settings ▸ About ▸ Reset</b>, then delete the app. Or run <code>Tools/uninstall.sh /Applications/StillOn.app</code>, which restores normal sleep, removes the helper and preferences, and deletes the app. Agent hooks stay until you remove them in <b>Settings ▸ Agents</b>.
</details>

## For developers

<details>
<summary><b>Build from source</b></summary>

```bash
git clone https://github.com/xAdriF/StillOn.git
cd StillOn
open StillOn.xcodeproj           # then ⌘R
```

Or from the terminal:

```bash
Tools/build.sh release           # universal Release build
Tools/package.sh                 # DMG + ZIP in dist/
xcodebuild -scheme StillOn -destination 'platform=macOS' test   # 84 tests
```

Builds go to `build.noindex/` so Launchpad never shows them as extra copies. Signing, notarization and releases are covered in [Distribution](Docs/DISTRIBUTION.md). Requires Xcode 16+.
</details>

<details>
<summary><b>Architecture</b></summary>

```text
StillOn/                  native macOS app (SwiftUI + AppKit)
├── App/              entry point, AppDelegate, AppState (composition root)
├── Core/             domain models, command runner, app info
├── PowerManagement/  IOKit assertions, pmset probe, helper client, PowerManager
├── AgentDetection/   process scanner, hook store, activity resolver, AgentMonitor
├── Providers/        declarative agent descriptors + hook installers
├── Automation/       the only component allowed to engage protection
├── Control/          terminal commands and Shortcuts actions
├── Safety/           pure safety policy + SafetyManager
├── MenuBar/          status item, popover panel, windows, icon factory
├── Views/            SwiftUI popover, settings, onboarding, design system
├── Persistence/      settings, crash-recovery journal
├── Notifications/    local notifications
├── Diagnostics/      in-memory log, CLI diagnostics and setup, debug tools
└── Resources/        assets and translations (English, Spanish)
StillOnHelper/        privileged LaunchDaemon (XPC, one allow-listed setting)
StillOnTests/         84 unit tests
```

The `Active` state is a consequence of verified mechanisms, never an intention. More in [Architecture](Docs/ARCHITECTURE.md).
</details>

<details>
<summary><b>Diagnostics and headless setup</b></summary>

```bash
S=/Applications/StillOn.app/Contents/MacOS/StillOn

$S --diagnostics            # macOS, SleepDisabled, helper, lid, agents, signing
$S --setup hooks            # install agent hooks (no admin rights)
$S --setup closed-lid       # install the helper, prove it works, restore
$S --setup login-item       # open StillOn at login
$S --setup restore-sleep    # recovery: force SleepDisabled back to 0
$S --setup all              # everything
```

**Settings ▸ About** shows the same diagnostics plus a local event log you can copy.
</details>

<details>
<summary><b>Tests and verification on real hardware</b></summary>
<br>

The 84 unit tests cover the safety policy, agent state resolver, process classification, `pmset` parsing, hook events and installers, the agent-finish watcher, terminal command parsing, and settings.

The physical lid-close protocol and a heartbeat verifier are in [Testing](Docs/TESTING.md):

```bash
Tools/heartbeat.sh 1800 ~/Desktop/stillon-heartbeat.log   # close the lid
Tools/verify_heartbeat.sh ~/Desktop/stillon-heartbeat.log # open it, then run
```

Verified on a MacBook Air (Apple M4, macOS 26.6.2, Xcode 26.0.1):

- Power assertions are created and released correctly; `SleepDisabled` is applied, read back and restored.
- The helper installs and passes `--setup closed-lid` end to end.
- 50+ rapid on/off taps end in the last requested state, with nothing stuck.
- A hook payload containing a secret prompt left no trace of it on disk.
- The app quits cleanly and restores the sleep setting.

Not verifiable here: a physical lid close on every model, notarization (needs an Apple Developer account), and running the Intel slice on Intel hardware.
</details>

## Documentation

[Technical feasibility](Docs/TECHNICAL_FEASIBILITY.md) ·
[Architecture](Docs/ARCHITECTURE.md) ·
[Compatibility](Docs/COMPATIBILITY.md) ·
[Testing](Docs/TESTING.md) ·
[Security](Docs/SECURITY.md) ·
[Privacy](Docs/PRIVACY.md) ·
[Distribution](Docs/DISTRIBUTION.md)

## Contributing

Bug reports, ideas and pull requests are welcome — please read [CONTRIBUTING.md](CONTRIBUTING.md) first. Security issues follow [SECURITY.md](SECURITY.md).

## Author

<a href="https://github.com/xAdriF"><img src="https://github.com/xAdriF.png?size=120" width="60" align="left" alt="Adrián Fernández Murias"></a>

Made by **[Adrián Fernández Murias](https://github.com/xAdriF)**.<br>
If StillOn saves one of your agent runs, a ⭐ on the repo is much appreciated.

<br clear="left">

## License

[MIT](LICENSE). No third-party dependencies: StillOn is built only on Apple frameworks, and SF Symbols are used under Apple's license.

StillOn is an independent project and is not affiliated with Anthropic, OpenAI, Google, GitHub or any agent vendor. Product names are used only to describe compatibility.

<p align="center"><sub>StillOn — Close your laptop. Keep your AI working.</sub></p>
