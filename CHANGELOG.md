# Changelog

All notable changes to StillOn are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [1.0.0] — 2026-11-18

First public release.

### Added

- Menu bar app that keeps a Mac awake with a standard IOKit assertion.
- Closed-lid protection through the documented `SleepDisabled` setting and a
  privileged helper installed with administrator approval.
- Manual switch plus timers from 15 minutes to 24 hours, or no limit.
- Verified states: `Active` only after the system setting is read back.
- Safety limits: battery floor, optional power-adapter requirement, optional
  maximum session length, and thermal-pressure checks.
- Crash recovery: journaled power changes and a helper lease that restores the
  previous setting after a crash or force-quit.
- Detection for 13 coding agents plus custom CLI commands, with optional hooks
  for exact task boundaries. Hooks whose StillOn binary was moved or deleted
  are repaired automatically at launch, and they prefer the copy installed in
  /Applications.
- Optional *Turn off when my agents finish*: protection ends a few minutes
  after every agent that was working stops. Off by default.
- Shortcuts actions (*Keep Mac Awake*, *Allow Mac to Sleep*, *Is StillOn On?*)
  and terminal commands `--on [duration]`, `--off` and `--status`.
- Arrowless menu bar popover that accepts keyboard input and closes on Escape.
- A clear banner when a safety limit blocks protection, with the one action
  that unblocks it.
- English and Spanish localization.
- Onboarding, settings, diagnostics, and headless setup commands.
- Universal build for Apple silicon and Intel.
- Windows 10/11 app with a system-tray popover, a privileged helper service for
  the lid-close power action, battery/adapter safety limits, and the same 13
  agent integrations. The Windows app is maintained in a separate repository.

### Fixed

- Settings switches now redraw when clicked.
- "Turn off when my agents finish" also counts hook-reported tasks that start and
  end between two checks.
- Turning protection off after the Mac woke up, or after relaunching with a
  timer running, now restores the original sleep setting instead of leaving
  sleep disabled.
- Desktop apps (Claude, ChatGPT's bundled Codex helpers) are no longer counted
  as their command-line agents.
- Agent detection descriptions are localized.

### Security

- The helper exposes one allow-listed operation: `pmset disablesleep`.
- No network code, accounts, analytics, or telemetry.
- No access to prompts, code, transcripts, or project files.

[1.0.0]: https://github.com/xAdriF/StillOn/releases/tag/v1.0.0
