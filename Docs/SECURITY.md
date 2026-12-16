# Security

## Threat model

StillOn runs with the user’s privileges and installs a root helper to change one
power setting. The relevant risks are:

1. A local process gaining root through StillOn’s helper.
2. A third party silently changing system sleep behaviour.
3. StillOn leaving a machine unable to sleep after it is gone.
4. Privacy leakage from agent observation.
5. Supply-chain or network exposure.

## Privileged helper

### Minimal surface

The daemon exposes exactly five XPC methods:

| Method | Effect |
|---|---|
| `ping` | Returns a version string |
| `getSleepDisabled` | Reads and parses `pmset -g` |
| `setSleepDisabled(_:leaseSeconds:)` | Runs `/usr/bin/pmset -a disablesleep 0|1` |
| `renewLease(_:)` | Extends the safety lease |
| `uninstall` | Restores sleep, removes the launchd job and binary |

There is no generic “run command” method. Arguments are constructed internally
from a `Bool`; no caller-supplied string ever reaches `Process`. The helper does
not read files owned by other users, does not open network sockets, and does not
link against third-party code.

### Client authentication

Every incoming connection is validated with `SecCodeCopyGuestWithAttributes`
(by PID) and `SecCodeCopySigningInformation`:

- the client’s signing identifier must equal `com.stillon.StillOn`;
- if the helper itself has a Team ID, the client’s Team ID must match it.

Only then is the exported object attached to the connection.

**Development caveat:** ad-hoc signed builds have no Team ID (the helper logs
`accepting ad-hoc signed client`). In that configuration the identifier check is
the only available signal, and a determined local attacker could re-sign a
binary with the same identifier. Production builds must be signed with a
Developer ID, which enables the Team ID check. This is documented rather than
hidden; it is inherent to unsigned local development.

### Installation paths

1. **Preferred:** `SMAppService.daemon` registers the bundled LaunchDaemon. The
   daemon must be signed; macOS manages lifecycle and removal.
2. **Fallback (development or non-team builds):** one explicit administrator
   authorization installs the same binary at
   `/Library/PrivilegedHelperTools/com.stillon.helper`, root:wheel, mode 0755, and
   a launchd plist at `/Library/LaunchDaemons/com.stillon.helper.plist`, mode 0644.
   The command is fixed; paths are shell-quoted and AppleScript-escaped.
3. **Last resort:** a single `pmset` transition through SecurityAgent
   (`do shell script … with administrator privileges`). Used only when a helper
   cannot be installed, and only after an explicit user action.

### When a password prompt may appear

| Action | May prompt |
|---|---|
| Settings ▸ Power ▸ Install closed-lid support | yes (once) |
| Onboarding ▸ Set up closed-lid support | yes (once) |
| Turning the main switch on **before** setup | **no** — keeps idle-sleep protection only |
| Releasing protection, heartbeat, recovery, quit | **no** |

Release paths pass `allowPrompt: false`. If the helper is unreachable at that
moment, StillOn never opens a password dialog: it records the failure and the
helper's 90-second lease restores the previous sleep setting by itself. This was
verified by inspecting the code path and by a forced-loss test during
development.

### Restoring normal behaviour

- The previous `SleepDisabled` value is read first and restored on release — not
  blindly set to `0`.
- The journal (`power-ledger.json`) records the intent before the change.
- The helper enforces a lease: without a renewal every 20 s, it restores the
  previous value after ~90 s. A crashed or force-quit app cannot strand the Mac
  in “never sleep”.
- On boot the daemon restores a state file left by a previous session unless a
  client reconnects within 90 s.
- Uninstall removes the daemon, the binary, the runtime state and restores sleep.

## Shortcuts and terminal control

`StillOn --on/--off/--status` reach the running app through a local
distributed notification; Shortcuts actions run inside the app. Any process of
the logged-in user can post that notification, just as it could click the
menu bar item or run `pmset`. What it can ask for is limited to on, off and
status, through the same safety limits as the switch. It cannot install the
helper or trigger an administrator prompt the user has not already agreed to,
and nothing crosses the network.

## No private APIs, no kernel extensions

The app uses only public frameworks: IOKit power assertions, IOPS power sources,
the IORegistry, `libproc`/`sysctl`, `NSXPCConnection`, `ServiceManagement`,
`UserNotifications`, `Security`. There is no `dlopen`, no KEXT, no
`NOPRIVATE`-evading call, and no binary patching.

`pmset` is invoked at a fixed path with fixed arguments. The app treats its
output as text and validates it before trusting it.

## Privacy

- No networking code at all: no `URLSession`, no sockets, no analytics SDK.
- Process observation is limited to: executable path, argv (for provider
  markers), PID, start time and CPU counters, and only for processes owned by the
  current user.
- Environment variables, working directories, open files and file contents are
  never read.
- Hook payloads are consumed and discarded; only
  `{agent, event, session, timestamp}` is persisted. Verified: a payload with a
  secret prompt produced a file without it.
- The diagnostic log is a bounded in-memory ring buffer (200 entries) with fixed
  categories. It is never uploaded.

See [PRIVACY.md](PRIVACY.md).

## Data at rest

| Path | Contents | Permissions |
|---|---|---|
| `~/Library/Application Support/StillOn/Settings` (UserDefaults) | preferences | user |
| `…/AgentEvents/` | transient hook events | 0700, consumed |
| `…/State/power-ledger.json` | previous/applied sleep setting | 0600 |
| `/var/run/com.stillon.helper.state` | helper lease state | root |

No credentials, tokens or personal content are stored.

## Tampering detection

While protecting, StillOn reads `SleepDisabled` back every 20 seconds. If another
tool turns it off, the app moves to **Attention Required** and tells the user
instead of continuing to claim protection. Conversely, StillOn will not adopt a
setting it did not create (it restores the value it found).

## Uninstall

`Settings ▸ About ▸ Reset` or `Tools/uninstall.sh`. Both restore sleep, boot out
the daemon, delete helper files, preferences and application support. Hook entries
in `~/.claude/settings.json` are left for the user to remove deliberately from
Settings ▸ Agents.

## Reporting a vulnerability

This is a local-only utility with no server component. If you find an issue,
include the output of:

```bash
/Applications/StillOn.app/Contents/MacOS/StillOn --diagnostics
```

and a description of the reproduction steps. Do not include prompts, project
paths, or other personal content.
