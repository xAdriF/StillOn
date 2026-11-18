# Privacy

## Summary

StillOn collects nothing. There is no account, no telemetry, no analytics, no
crash uploader, and no network client in the binary.

## What StillOn reads

| Data | Why | Stored? |
|---|---|---|
| Battery percentage, charging state, AC/battery source | Safety limits, UI | No (in memory) |
| Low Power Mode, thermal pressure | Safety decisions | No |
| `pmset` output | Verify the sleep setting | Journal: previous/applied booleans only |
| Lid state (`AppleClamshellState`) | Warnings and state | No |
| Process executable names, argv markers, PIDs, CPU counters | Agent detection | No; latest state in memory |
| Hook events from agents you connect | Task boundaries | Only agent name, event name, session id, timestamp |
| Your preferences | Settings | Yes, in `UserDefaults` |
| Local diagnostic messages | Troubleshooting | Yes, in memory only (200 entries) |

## What StillOn never reads

- Prompt text, model responses, transcripts, tool inputs or outputs.
- Source code, file contents, or project paths.
- Shell history, environment variables, or SSH keys.
- Other users’ processes, files, or network traffic.
- Your screen, camera, microphone, or input.

The Claude Code hook receives a JSON payload on stdin that *does* contain prompt
text. StillOn’s hook process reads it only to extract `session_id`, then discards
it. This is covered by a unit/integration test that embeds a sentinel string and
asserts it never reaches disk.

## Where data lives

```
~/Library/Application Support/StillOn/
├── AgentEvents/     transient JSON, consumed within seconds (0700)
└── State/           power-ledger.json, 0600
```

Preferences live in `~/Library/Preferences/com.stillon.StillOn.plist`.
The privileged helper keeps one lease file at `/var/run/com.stillon.helper.state`.

On Windows, the equivalent data lives in:

```text
%LOCALAPPDATA%\StillOn\
├── settings.json
├── AgentEvents\      transient hook JSON
└── State\            startup/plugin diagnostics

%PROGRAMDATA%\StillOn\
├── helper.token       random named-pipe token
└── lid-backup.json    original lid action, only while protection is applied
```

The Windows service is local only. It listens on a named pipe, validates a
random token, and accepts only `status`, `apply`, `renew`, and `restore`.

## Deleting everything

```bash
Tools/uninstall.sh /Applications/StillOn.app
```

or **Settings ▸ About ▸ Reset**. This removes the helper, preference domain,
application support folder and the app. Remember to remove the StillOn hook from
`~/.claude/settings.json` (Settings ▸ Agents does this for you).

## Notifications

Notifications are optional, local, and contain no project names. Examples:
“StillOn is active”, “Task finished”, “Protection stopped”. They are delivered by
`UNUserNotificationCenter`; disabling them has no other effect.

## Diagnostics you choose to share

`Settings ▸ About ▸ Copy diagnostics` and `--diagnostics` produce machine-level
facts: macOS version, sleep setting, helper state, agent names, PIDs, and file
paths under your home directory. Review before posting publicly.
