# Security Policy

## Supported versions

| Version | Supported |
|---|---|
| 1.x | Yes |
| Older | No |

Only the latest release is supported with security fixes.

## Reporting a vulnerability

Please **do not open a public issue** for a security problem.

Use GitHub’s private vulnerability reporting:

1. Open the **Security** tab of [xAdriF/StillOn](https://github.com/xAdriF/StillOn).
2. Click **Report a vulnerability**.
3. Include the affected version, macOS version, reproduction steps, and the impact you expect.

You will receive a reply as soon as the report has been reviewed. Please allow time for a fix and a coordinated release before publishing details.

## Scope

StillOn runs with the user’s normal permissions. On macOS, and only after explicit approval, it installs a privileged helper that can change **one** setting: `pmset disablesleep`. On Windows, it installs a service that can change **one** power setting: the lid-close action. Reports are especially welcome for:

- Privilege escalation or bypass of the macOS helper or the Windows service.
- Named-pipe authentication or token handling in the Windows helper.
- Command injection through process names, argv, agent hooks, or settings.
- Path traversal or symlink attacks in hook files, the spool directory, or the recovery journal.
- XPC authentication or lease bypass.
- Leaving `SleepDisabled` enabled after a crash, quit, update, or uninstall.
- Reading data the app claims not to read (prompts, transcripts, project files).

## Out of scope

- macOS itself sleeping when the lid closes without the helper installed. That is documented behavior.
- Battery drain while protection is intentionally active.
- Issues that require disabling System Integrity Protection, running as root, or modifying the app bundle.
- Gatekeeper or SmartScreen warnings for unsigned releases.
- Social-engineering or physical-access attacks.

## Design references

- [Architecture](Docs/ARCHITECTURE.md)
- [Security model](Docs/SECURITY.md)
- [Privacy](Docs/PRIVACY.md)
- [Distribution and signing](Docs/DISTRIBUTION.md)
