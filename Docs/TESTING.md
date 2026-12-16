# Testing

Two kinds of evidence are used in this project:

1. **Automated unit tests** for every pure decision.
2. **Physical/integration tests** for anything that touches the machine.

StillOn deliberately separates “the UI says Active” from “the process is still
running”. Only the second is proof.

## Unit tests

```bash
xcodebuild -scheme StillOn -destination 'platform=macOS' test
```

Current result on macOS 26.6.2 / Xcode 26.0.1:

```
Executed 84 tests, with 0 failures
```

| Suite | Covers |
|---|---|
| `SafetyPolicyTests` (11) | battery floor, adapter requirement, AC exemption, thermal critical/serious, lid warning, Low Power Mode, desktops |
| `AgentActivityResolverTests` (12) | hook authority, waiting-for-input, finished only from hooks, stale hooks, moderate CPU is not work, CPU heuristic, idle vs unknown, disabled/not-installed |
| `ProcessClassificationTests` (10) | direct executables, node-launched Claude Code argv, all four built-ins, unrelated processes, self-exclusion, custom agents, key round-trip, nanosecond overflow safety |
| `PowerSettingsParsingTests` (9) | `SleepDisabled` 1/0/absent, output validation, AC parsing, capability semantics, state optimism guard, ledger codable |
| `HookIntegrationTests` (10) | event mapping, spool drain/consume, stale events, `settings.json` merge preserving user hooks, idempotency, uninstall isolation, invalid JSON left untouched, AppleScript escaping |
| `SettingsStoreTests` (7) | defaults, provider toggles, custom agent persistence, power reset, timer presets, timer descriptions, mode copy |
| `FormattingTests` (3) | short durations, clock durations, countdown rounding |

Not unit-tested (requires hardware or privileges) and covered manually below:
helper installation, physical lid close, notarization, Intel runtime.

## Integration tests performed

These were executed on the development machine.

### Privileged helper and closed-lid setting

```bash
/Applications/StillOn.app/Contents/MacOS/StillOn --setup closed-lid
```

Observed (after approving the administrator dialog):

```
▸ Closed-lid helper
  Requesting administrator approval (a system dialog will appear)…
  ✓ Helper installed at /Library/PrivilegedHelperTools/com.stillon.helper
  ✓ Helper reachable over XPC
  Current SleepDisabled: 0
  Applying SleepDisabled=1…
  ✓ Verified: `pmset -g` reports SleepDisabled 1
    The lid can now be closed without suspending the Mac.
  ✓ Restored SleepDisabled to 0

PASS — the closed-lid mechanism works on this Mac.
```

### The switch engages, applies SleepDisabled and releases

```bash
# deterministic busy agent named "claude"
cat > /tmp/busy.swift <<'EOF'
import Foundation
var a: Double = 1
while true { a *= 1.000001; if a > 1_000_000 { a = 1 } }
EOF
swiftc -O /tmp/busy.swift -o /tmp/fakebin/claude
/tmp/fakebin/claude &
/Applications/StillOn.app/Contents/MacOS/StillOn &
# then turn the main switch on, wait, and turn it off
```

Timeline measured every 2 seconds with the helper installed:

```
t=2s  SleepDisabled=0 assertion=0
t=6s  SleepDisabled=0 assertion=0
t=8s  SleepDisabled=1 assertion=1     ← agent detected, protection verified
t=10s SleepDisabled=1 assertion=1
     (agent stopped)
t=20s SleepDisabled=0 assertion=0     ← released after grace
```

`pmset -g assertions` additionally showed:

```
pid …(StillOn): ... PreventUserIdleSystemSleep named: "StillOn is protecting an AI task"
```

### Timer expiry

A short timer was started through the debug entry point (6 seconds); protection
engaged and was fully released after the deadline.

### Hook privacy

```bash
echo '{"session_id":"test-session-123","prompt":"TOP-SECRET-PROMPT"}' \
  | /Applications/StillOn.app/Contents/MacOS/StillOn --hook claude PreToolUse
cat ~/Library/Application\ Support/StillOn/AgentEvents/*.json
```

Observed:

```json
{"session":"test-session-123","timestamp":1794907294.5267,"agent":"claude","event":"PreToolUse"}
```

The prompt string was not present. Exit status `0` (agents are never blocked).

### Clean quit restores state

```bash
STILLON_QUIT_AFTER=6 /Applications/StillOn.app/Contents/MacOS/StillOn
pmset -g assertions | grep StillOn   # no output
```

### Diagnostics

```bash
/Applications/StillOn.app/Contents/MacOS/StillOn --diagnostics
```

Verified output includes macOS version, `SleepDisabled`, helper presence, journal
state, clamshell state, per-provider installation/hook/process information and
code-signature status.

### Universal build

```bash
xcodebuild -scheme StillOn -configuration Release -destination 'generic/platform=macOS' \
  ARCHS='arm64 x86_64' ONLY_ACTIVE_ARCH=NO build
lipo -info .../StillOn.app/Contents/MacOS/StillOn
# x86_64 arm64
```

## Physical test protocol (closed lid)

This is the only way to prove the headline feature. It needs a laptop, a charger
(optional but recommended), and about 20 minutes.

### Preparation

```bash
# 1. Build and install
Tools/build.sh release
cp -R build.noindex/Build/Products/Release/StillOn.app /Applications/

# 2. Install closed-lid support (approve the administrator prompt)
open -a /Applications/StillOn.app
# Settings ▸ Power ▸ Install closed-lid support

# 3. Confirm the setting can be applied
pmset -g | grep SleepDisabled       # empty before enabling
```

### Procedure

1. Start the heartbeat writer (writes a timestamp every 5 seconds):

   ```bash
   Tools/heartbeat.sh 900 ~/Desktop/stillon-heartbeat.log
   ```

2. Start a long task (any agent, or this deterministic stand-in):

   ```bash
   /tmp/fakebin/claude   # or: claude -p "run a long refactor"
   ```

3. Confirm StillOn shows **Active** and *Closed lid ready*. On battery, read the
   warning — it is expected.

4. Close the lid. Wait at least 10 minutes. Do not open it early to “check”.

5. Open the lid. Stop the heartbeat (`Ctrl-C`).

6. Verify:

   ```bash
   Tools/verify_heartbeat.sh ~/Desktop/stillon-heartbeat.log
   pmset -g | grep SleepDisabled       # empty again after the task ends
   ```

### Pass criteria

| Observation | Meaning |
|---|---|
| No gaps > 15 s in the heartbeat log | The process ran while the lid was closed |
| `VERDICT: no suspension detected` | Machine did not sleep |
| Popover showed **Active** | Mechanisms were verified before closing |
| `SleepDisabled` cleared afterwards | Restoration worked |
| Timestamps in the agent’s own output continue | Independent confirmation |

A gap proves sleep even if the UI said Active — that is exactly the failure mode
StillOn is built to avoid claiming.

### Negative control (recommended)

Repeat once **without** installing the helper. The app should show **Limited
Support**, and the heartbeat log should show a gap roughly at the moment the lid
closed. This validates that the test can detect sleep at all.

### Interpreting failures

| Symptom | Likely cause |
|---|---|
| Gap at lid close, UI said Active | `SleepDisabled` was reset by another tool, or the helper lease expired (app quit) |
| No gap but UI said Limited | Clamshell mode with external display/power already active |
| Helper install fails | MDM policy blocks launch daemons, or the app was moved after install |
| App shows Unsupported | macOS does not expose the setting on this hardware |

## Manual QA checklist

- [ ] Menu bar icon appears; left click opens the popover; right click shows the menu.
- [ ] Icon shows a dot when active, hollow when limited, none when inactive.
- [ ] Popover height adapts and never clips.
- [ ] Main switch engages and releases protection.
- [ ] Turning the switch off restores sleep settings immediately.
- [ ] Timer: choose 15 minutes; countdown appears; protection ends at the deadline.
- [ ] Timer: a custom length (e.g. 47 minutes) starts and shows “ends in 47m”.
- [ ] Timer: “No limit” clears the timer while protection stays on.
- [ ] Agents are listed with their state and never change protection by themselves.
- [ ] Rapidly toggling the switch ten times settles on the last requested state.
- [ ] Battery floor: set to a value above the current charge; protection stops.
- [ ] Unplug the adapter with “Require power adapter” on; protection stops.
- [ ] Onboarding: all three steps, back/continue, finish; Settings opens afterwards.
- [ ] Settings: every tab renders, controls persist across relaunch.
- [ ] Install/remove Claude hooks; inspect `~/.claude/settings.json` manually.
- [ ] Remove the helper; `SleepDisabled` returns to its previous value.
- [ ] Quit; no StillOn assertion remains (`pmset -g assertions`).
- [ ] Force quit while active; helper restores within ~90 s.
- [ ] Reboot while active; setting is restored and no stale journal remains.
- [ ] Light/Dark/System appearance and Reduce Transparency.
- [ ] Language: Sistema / English / Español; relaunch applies it; every screen is translated.
- [ ] App icon, popover mark, About wordmark and menu bar glyph use the project brand.
- [ ] VoiceOver: switch announces On/Off, status pill announces its label.

## CI notes

`xcodebuild … test` requires a logged-in GUI session because the test bundle is
hosted by the app. For headless CI, run the pure-logic suites with a hostless
test plan or execute the same assertions through `swift test` in a future
package split. The app itself never requires network access.
