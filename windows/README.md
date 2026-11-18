# StillOn for Windows

StillOn keeps a Windows PC awake while coding agents work, including with the
lid closed. It is the Windows companion to the native macOS app in this
repository; both share the same product rules and visual language.

> **Status:** 1.0.0. The core logic is covered by tests and the app builds and
> packages in CI. Closed-lid behavior depends on the laptop firmware and on
> Modern Standby support, so test it on your own machine before relying on it.

<p align="center">
  <img src="../Docs/images/windows-limited.png" width="300" alt="StillOn for Windows without the closed-lid helper">
</p>

## Requirements

- Windows 10 22H2 or Windows 11.
- x64 PC. An ARM64 build can be produced from source.
- Administrator approval **once** to install the closed-lid helper.
- .NET 8 SDK to build from source.

## Install

1. Download **StillOn-1.0.0-x64-setup.exe** from
   [Releases](https://github.com/xAdriF/StillOn/releases/latest).
2. Run the installer and launch StillOn.
3. Open **Settings ▸ Power** and choose **Install closed-lid support**. Windows
   asks for administrator approval once.

The installer is not code-signed yet, so SmartScreen may ask you to confirm the
publisher. Choose **More info ▸ Run anyway** only if you downloaded the file from
this repository.

There is also a portable ZIP. It does not install anything, but closed-lid
support still needs the one-time helper installation.

## How it works

| Goal | Mechanism |
|---|---|
| Prevent idle sleep | `SetThreadExecutionState(ES_CONTINUOUS \| ES_SYSTEM_REQUIRED)` on a dedicated thread |
| Survive the lid closing | Change the active power scheme's **lid close action** to *Do nothing* (AC and battery) |
| Restore everything | A privileged service keeps the original values, renews a lease, and restores them on stop, timeout, service restart, or reboot |
| Detect agents | WMI process names and command lines, plus optional Claude Code, Codex, and OpenCode hooks |

The helper is a Windows service named **StillOnHelper**. It exposes a local
named pipe with a random token and accepts four commands: `status`, `apply`,
`renew`, and `restore`. It cannot run arbitrary commands, and it changes only the
documented `SUB_BUTTONS / LIDACTION` power setting.

The app never reads prompts, source files, or transcripts. It reads process
names, command lines, CPU counters, and the power state.

## Safety

- Battery floor (default 20 %), optional “require power adapter”, and a maximum
  session length.
- Protection stops automatically when the floor is reached, the adapter is
  required but missing, or the maximum duration expires.
- The helper lease restores the lid action if StillOn crashes or is killed.
- The helper restores any stale backup when the service starts after a reboot.
- Never leave a working laptop in a bag or another unventilated space.

## Verify on your laptop

Follow [TESTING.md](TESTING.md) once on the machine you rely on. It covers the
physical lid close, crash recovery, UAC cancellation, battery limits, and
uninstall.

### Modern Standby

Some laptops use Modern Standby (S0). Changing the lid action to *Do nothing* is
not always enough on those machines, because firmware may still enter connected
standby. Test with a timer and check that the agent keeps running after closing
the lid. If your model refuses, keep the laptop open or use the manufacturer's
“presentation mode”.

## Build

```powershell
dotnet test windows/StillOn.Windows.sln -c Release
powershell -ExecutionPolicy Bypass -File windows/build.ps1 -Runtime win-x64
```

The script publishes a self-contained single-file app and helper, writes
`windows/dist/StillOn-1.0.0-win-x64.zip`, and builds the installer when
[Inno Setup 6](https://jrsoftware.org/isinfo.php) is installed.

For ARM64:

```powershell
powershell -ExecutionPolicy Bypass -File windows/build.ps1 -Runtime win-arm64
```

## Project layout

```text
windows/
├── src/StillOn.Core/             pure models, safety policy, timers, classifier
├── src/StillOn.Windows/          Avalonia tray app and Windows services
├── src/StillOn.Helper/           privileged Windows service
├── src/StillOn.Helper.Contracts/ named-pipe protocol
├── tests/StillOn.Core.Tests/     40 unit tests
├── installer/StillOn.iss         Inno Setup script
└── build.ps1                     publish, zip, installer
```

## Uninstall

Use **Settings ▸ Apps ▸ StillOn ▸ Uninstall**. The uninstaller stops and removes
the helper service, restores the original lid action, and then removes the app.
You can also remove closed-lid support first from **Settings ▸ Power**.

## Limitations

- Code signing and notarization are not configured yet; SmartScreen will warn.
- The app reports temperature as nominal because Windows does not expose a
  reliable cross-vendor thermal API without vendor drivers.
- Agent hooks are available for Claude Code, Codex, and OpenCode. Other agents
  are detected by process name and command line, so task boundaries are
  estimated.
- The tray window is positioned near the primary taskbar and does not follow the
  tray icon across monitors yet.
- The Mac app remains the native Swift app; this folder does not replace it.
