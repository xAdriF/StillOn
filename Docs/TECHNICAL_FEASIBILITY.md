# Technical feasibility: keeping a MacBook awake with the lid closed

This document records the research that shaped StillOn, including measurements
taken on the development machine. It explains what macOS actually allows, what
it refuses, and why StillOn is built the way it is.

Test machine: MacBook Air `Mac16,12`, Apple M4, macOS 26.6.2 (25G83), Xcode 26.0.1.

---

## 1. The four different “sleeps”

macOS distinguishes states that users often conflate:

| Concept | What triggers it | Controlled by |
|---|---|---|
| **Display sleep** | Inactivity timer | `displaysleep` in `pmset` |
| **Idle system sleep** | Inactivity timer, no assertions | `sleep` in `pmset` |
| **Clamshell sleep** | Physical lid close | Firmware/powerd, `AppleClamshellCausesSleep` |
| **Hibernation / standby** | Deep sleep after suspend | `hibernatemode`, `standby` |

Disabling one does **not** disable the others. In particular, preventing idle
sleep has no effect on what happens when the lid closes: the lid switch is a
hardware event handled by `powerd`, above the level of application assertions.

Apple’s own documentation for clamshell mode describes the supported consumer
scenario: external display, power adapter, and keyboard/mouse — i.e. using the
Mac as a desktop with the lid shut.

## 2. What IOPMAssertion can and cannot do

`IOPMAssertionCreateWithName` is the public, unprivileged API behind
`caffeinate`. Measured on the test machine:

```
PreventUserIdleSystemSleep: SUPPORTED
PreventUserIdleDisplaySleep: SUPPORTED
PreventSystemSleep: SUPPORTED
InternalPreventDisplaySleep: SUPPORTED
NetworkClientActive: SUPPORTED
custom assertion 'Clamshell': rc=-536870206 rejected
```

The last line matters: the kernel only accepts documented assertion types. There
is no assertion that means “ignore the lid”. `caffeinate -s` maps to
`PreventSystemSleep`, which is only honoured on AC power and still does not
prevent clamshell sleep. This is the single most common misunderstanding in
tools that promise closed-lid operation.

**Conclusion:** assertions are the correct mechanism for idle sleep (lid open),
and are never sufficient for lid-closed operation.

## 3. The lid switch

The lid state is exposed in the IORegistry and can be read without privileges:

```
$ ioreg -r -k AppleClamshellState -d 4
  "AppleClamshellCausesSleep" = No
  "AppleClamshellState" = No
```

`AppleClamshellState` reports whether the lid is closed;
`AppleClamshellCausesSleep` reports whether the current power policy will sleep
on close. When the lid closes and sleep is allowed, `powerd` suspends the machine
almost immediately — far too fast for an application to react after the fact.
Any solution must therefore be **pre-emptive**, armed before the lid closes.

StillOn uses this registry data for UI state and safety warnings, and polls it
only while protection is active (a cheap read, no notification storm).

## 4. `pmset` and `SleepDisabled`

`pmset` exposes a system-wide setting that disables sleep at the power-management
level:

```bash
sudo pmset -a disablesleep 1    # keep running with the lid closed
sudo pmset -a disablesleep 0    # restore
pmset -g                        # prints "SleepDisabled 1" only while enabled
```

Measured on this OS:

- `strings /usr/bin/pmset` contains `disablesleep` and `SleepDisabled`;
- `pmset -g` omits the key when the setting is 0 — absence means disabled;
- reading requires no privileges; **writing requires root**;
- the setting persists across reboots until it is changed.

This is the only public, documented-by-the-tool mechanism that prevents clamshell
sleep without external display hardware. It is not exposed as a framework API,
and it is a system-wide switch rather than a per-app request. Consequences that
shaped the design:

1. It must be treated as a privileged operation, not a user-default tweak.
2. It must be journaled and restored, because it persists beyond the app’s life.
3. It must never be enabled silently: macOS has no per-app consent for it.

### Is it safe?

`SleepDisabled` does exactly one thing: it stops the system from sleeping. It
does not disable thermal protection, fan control, or the battery’s own
protection circuits. A closed MacBook under sustained load will get warm and
throttle; that is why StillOn imposes battery floors, a maximum session length,
thermal checks and prominent warnings — and why the UI tells the user never to
put a working MacBook in a bag.

## 5. Privileged component options

| Option | Verdict |
|---|---|
| `SMAppService.daemon` + XPC (macOS 13+) | Preferred. Requires a real team signature; the daemon is managed by launchd and can be removed cleanly. |
| Helper installed by `SMJobBless` | Deprecated; `SMAppService` is the replacement. |
| One-shot `do shell script … with administrator privileges` | Works everywhere, prompts every transition. Used only as a last resort. |
| `sudo` + manual commands | Documented in the UI for users who prefer it. |
| Kernel extension / private IOKit calls | Rejected: deprecated, insecure, and unnecessary. |
| MDM configuration profile | A legitimate enterprise alternative, out of scope for a consumer utility. |

StillOn implements the first, falls back to the third, and documents the fourth.
On an ad-hoc signed development build `SMAppService.daemon` cannot register (no
Team ID), so the app installs the same signed helper binary as a launch daemon
with a single administrator authorization. Production builds use
`SMAppService` directly.

## 6. Verification strategy

Because the privileged setting is system-wide, StillOn never trusts a successful
call:

1. Read `SleepDisabled` before changing anything (journal it).
2. Ask the helper to apply the change.
3. Re-read `pmset -g` **from the app** (independent of the helper’s reply).
4. Only then publish `Active`.
5. Re-check every 20 seconds while engaged; if a third party changes the
   setting, move to `Attention Required` instead of lying.
6. On release, restore the *previous* value — not always `0` — so StillOn does not
   steal a setting that another tool owns.

## 7. Agent-side research

### Claude Code

Claude Code documents hooks in `settings.json` with events including
`SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Notification`,
`Stop`, `SubagentStop` and `SessionEnd`. Hooks receive a JSON payload on stdin and
a hook can be a shell command. StillOn installs one command per event.

Privacy decision: the hook payload contains prompt text and transcript paths.
StillOn’s hook process reads stdin only to extract `session_id`, discards the
rest, and writes `{agent, event, session, timestamp}`. Verified with a payload
containing `TOP-SECRET-PROMPT`: the resulting event file did not contain it.

### Codex CLI

Codex supports a `notify` command in `~/.codex/config.toml`, invoked with JSON on
completion (`agent-turn-complete`). StillOn can add it, but refuses to overwrite
an existing `notify` key and instead points the user at manual configuration.

### Gemini CLI, OpenCode, custom agents

No stable task-boundary hook is assumed. These providers use process name + argv
matching and CPU-time deltas. The resulting state is displayed as **estimated**,
never as verified, and `Finished` is only ever produced from a hook event.

## 8. What is officially supported

- Preventing idle sleep: **yes**, public API, no privileges.
- Preventing display sleep: **yes**, public API.
- Determining whether the lid is closed: **yes**, IORegistry.
- Keeping a laptop running with the lid closed: **no public per-app API**; only
  the system-wide `SleepDisabled` power setting (root), or clamshell mode with
  external display and power.
- Guessing whether an agent is “working”: **no** — hence multiple evidence
  levels and an explicit `Unknown` state.

## 9. Measured end-to-end result

With a busy process named `claude` running:

```
$ pmset -g assertions | grep -A1 StillOn
   pid 91906(StillOn): ... PreventUserIdleSystemSleep named: "StillOn is protecting an AI task"
```

After the agent was terminated and the grace period elapsed, the assertion was
gone. This confirms detection → automation → power → release. The closed-lid
half requires the administrator-approved helper and a physical lid close; the
protocol is in [TESTING.md](TESTING.md).
