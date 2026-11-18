# Architecture

StillOn is a small app with a strict rule: **only one component may change the
power state, and only after checking every precondition.**

## Layers

```text
┌──────────────────────────────────────────────────────────────┐
│  AppKit shell            StatusItemController, windows       │
│  SwiftUI                Popover, Settings, Onboarding        │
├──────────────────────────────────────────────────────────────┤
│  AppState               composition root, owns all services  │
├──────────────────────────────────────────────────────────────┤
│  AutomationManager      policy: when should we protect?      │
│      ├── AgentMonitor       who is working, with what proof? │
│      ├── SafetyManager      is it safe to keep running?      │
│      └── PowerManager       engage, verify, journal, release │
├──────────────────────────────────────────────────────────────┤
│  IOKit assertion     │  Privileged helper (XPC)  │ Recovery │
└──────────────────────────────────────────────────────────────┘
```

No view talks to a power API. No view talks to an agent provider. Everything
flows through `AppState` → `AutomationManager` → `PowerManager`.

## Files

| Path | Responsibility |
|---|---|
| `App/StillOnMain.swift` | `@main`, hook dispatch, CLI dispatch, AppKit bootstrap |
| `App/AppDelegate.swift` | lifecycle, wake notifications, deterministic quit |
| `App/AppState.swift` | builds the object graph; exposes UI-facing derived text |
| `Core/ProtectionModels.swift` | state enums, `ProtectionLevels`, capability, snapshot |
| `Core/AgentModels.swift` | agent states, evidence, confidence, summaries |
| `Core/CommandRunner.swift` | async `Process` execution with timeouts and pipe safety |
| `PowerManagement/IdleSleepAssertion.swift` | `IOPMAssertion` wrapper + lid reader |
| `PowerManagement/PMSettingsProbe.swift` | pure `pmset -g` parsing + read-back |
| `PowerManagement/PowerSourceMonitor.swift` | IOPS battery/AC, Low Power Mode, thermal |
| `PowerManagement/PrivilegedHelperManager.swift` | helper install, XPC client, admin fallback |
| `PowerManagement/PowerManager.swift` | engagement, verification, heartbeat, ledger |
| `AgentDetection/ProcessScanner.swift` | libproc enumeration, argv parsing, CPU ticks |
| `AgentDetection/AgentActivityResolver.swift` | pure state machine (testable) |
| `AgentDetection/AgentMonitor.swift` | sampling loop, merging, publishing |
| `AgentDetection/HookEventStore.swift` | JSON spool drain, event → state mapping |
| `AgentDetection/HookRunner.swift` | `StillOn --hook …` entry point |
| `Providers/AgentProvider.swift` | declarative descriptors + registry |
| `Providers/HookInstallers.swift` | Claude `settings.json`, Codex `config.toml` |
| `Automation/AutomationManager.swift` | user requests, timers, safety loop, notifications |
| `Safety/SafetyManager.swift` | `SafetyPolicy` (pure) + evaluation |
| `MenuBar/StatusItemController.swift` | status item, popover lifecycle, context menu |
| `MenuBar/WindowControllers.swift` | settings window, onboarding window |
| `MenuBar/MenuBarIconFactory.swift` | template glyph: brand logo mask + status dot |
| `Views/…` | popover, settings tabs, onboarding, design system, switch |
| `Persistence/SettingsStore.swift` | `UserDefaults`-backed observable settings |
| `Persistence/RecoveryLedger.swift` | crash journal for power changes |
| `Diagnostics/DiagnosticLog.swift` | bounded ring buffer + `os.Logger` |
| `Diagnostics/CLIDiagnostics.swift` | `--diagnostics` output |
| `Diagnostics/CLISetup.swift` | `--setup hooks|closed-lid|login-item|restore-sleep|all` |
| `App/LanguageManager.swift` | language override (`AppleLanguages`) and relaunch |
| `Resources/Localizable.xcstrings` | English + Spanish string catalog (350 keys) |
| `PowerManagement/HelperInstallerCommand.swift` | the single privileged install/uninstall command |
| `StillOnHelper/main.swift` | launchd daemon, XPC listener, lease, allow-listed `pmset` |

## Protection state machine

```text
             user on / timer
   ┌─────────┐ ─────────────────────────────► ┌────────────┐
   │ inactive│                                │ activating │
   └─────────┘ ◄────────── release ────────── └────────────┘
        ▲                                          │
        │                              assertion ok│ lid ok?
        │                                          ▼
        │                        ┌─────────┐   ┌─────────────────┐
        └──── release ──────────│ active  │   │ limitedSupport  │
                                 └─────────┘   └─────────────────┘

   attentionRequired  ← lease lost, setting changed by a third party,
                        restore failed, battery floor, thermal stop
   error              ← no mechanism could be engaged
   unsupported        ← the OS does not expose the required setting
```

`active` requires **all** of:

1. the idle assertion was created (kernel returned a non-zero ID), and
2. `SleepDisabled` was applied by the helper, and
3. the app itself read `SleepDisabled == 1` back from `pmset`.

If (1) succeeds and (2)/(3) fail, the state is `limitedSupport` and the UI says
so in plain language.

## Engagement rules

`AutomationManager.evaluate()` runs only while protection or a timer is active
(every two seconds), plus on demand when something changes:

1. **Safety** — if the policy says *stop* while protecting, release and notify.
2. **Maximum session** — hard ceiling, then release.
3. **Timer** — when the deadline passes, release and notify.

The user requests protection with the main switch or a timer. Requests are
serialized and last-value-wins, so rapid taps cannot interleave two power
operations. Nothing engages protection automatically.

Agent states are displayed for context only. They never start or stop
protection, and a visible process does not keep the Mac awake on its own.

## Idle behaviour

Resource use is tied to visibility and to an active session:

| Component | When it runs |
|---|---|
| `AgentMonitor` scanning | only while the popover or a StillOn window is visible |
| Hook-file housekeeping | one wake-up every 30 minutes |
| `AutomationManager.evaluate()` | only while protecting or a timer is active |
| `PowerManager` heartbeat | only while a power setting is engaged |
| `PowerSourceMonitor` polling | only while a window is visible or protection is on |
| Menu bar icon updates | Observation-driven; no timer |
| Popover SwiftUI tree | built on first open, released on close |

With the popover closed and protection off, StillOn measured **0.0 % CPU**,
**3 threads** and **38 MB** resident on the development machine. Opening the
popover for the first time took **~60 ms**; reopening rebuilds the tree in the
same range.

## Agent evidence model

| Evidence | Meaning | Confidence |
|---|---|---|
| `hook` | A documented agent hook fired | verified |
| `processActivity` | CPU above 8 % after exponential smoothing | estimated |
| `installed` | Binary found, no process | none |
| `none` | Nothing observed | none |

Rules enforced by `AgentActivityResolver` (unit-tested):

- no hook event ⇒ never `finished`;
- a visible process with low or moderate CPU (< 8 % smoothed) ⇒ `idle`, not
  `running` — node-based agents legitimately idle at several percent, and a false
  positive would keep a closed Mac awake indefinitely;
- a process younger than 8 s without CPU signal ⇒ `unknown`;
- hook `running` older than 3 min without a live process ⇒ not treated as running
  (covers an agent killed without `SessionEnd`);
- disabled or missing integration ⇒ `notDetected`.

## Concurrency

- `AppState`, `PowerManager`, `AgentMonitor`, `AutomationManager`, `SafetyManager`
  are `@MainActor @Observable`; SwiftUI observes them directly.
- Process scanning runs on a GCD queue and returns `Sendable` value types.
- Shell commands run through `CommandRunner` with a timeout and concurrent pipe
  draining (no deadlock, no zombie processes).
- XPC calls are wrapped in continuations with timeouts; a hung helper cannot
  freeze the UI.

## Crash recovery

Before applying `SleepDisabled`, StillOn writes `power-ledger.json` with the
previous and applied values. Recovery paths:

1. **Clean quit** — awaited restore, ledger removed.
2. **App crash / force quit** — the helper stops receiving lease renewals and
   restores the previous value after ~90 seconds.
3. **Reboot** — the daemon starts with a state file, gives a client 90 seconds to
   reconnect, then restores. The app also repairs its journal on launch.
4. **Third-party change** — detected by the 20-second read-back; the UI moves to
   `Attention Required` and offers a restore action.

## Why these choices

- **No daemon for the unprivileged half** — assertions belong to the process;
  keeping them in-app means they disappear automatically on crash.
- **No network layer at all** — there is no URLSession import in the project.
- **Declarative providers** — adding an agent is a struct literal, not new code
  in the monitor.
- **No sandbox** — the app must inspect the user’s own processes; the Mac App
  Store is not a target (see Distribution).
