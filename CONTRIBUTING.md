# Contributing to StillOn

Thanks for taking the time to improve StillOn. This document covers the development setup, the rules that keep power management safe, and what to include in a pull request.

## Before you start

- **Bugs and feature ideas:** open an issue with the template that fits.
- **Security issues:** do not open a public issue. Follow [SECURITY.md](SECURITY.md).
- **Large changes:** open an issue first so the approach can be discussed before you invest time in it.

## Requirements

- macOS 14 or later.
- Xcode 16 or later with the Command Line Tools.
- No third-party dependencies, package managers, or code generation steps are required.

## Build and test

```bash
git clone https://github.com/xAdriF/StillOn.git
cd StillOn
open StillOn.xcodeproj
```

Or entirely from the terminal:

```bash
Tools/build.sh          # Debug build + full test suite
Tools/build.sh release  # Universal Release build
```

Run a single test class or test method:

```bash
xcodebuild -scheme StillOn -destination 'platform=macOS' \
  -only-testing:StillOnTests/SafetyPolicyTests test
```

Windows:

```powershell
dotnet test windows/StillOn.Windows.sln -c Release
powershell -ExecutionPolicy Bypass -File windows/build.ps1 -Runtime win-x64
```

## Project rules

These are not style preferences; they protect users.

1. **Only `AutomationManager` may change protection.** Views and providers never call `PowerManager` or a power API directly.
2. **Verify, do not assume.** `Active` requires a successful assertion, an applied `SleepDisabled`, and a read-back from `pmset`.
3. **Journal before applying.** Any change to the sleep setting must be recoverable after a crash.
4. **Agents are informational.** Detection must never start or stop protection on its own.
5. **No network code.** The app has no analytics, telemetry, accounts, or remote configuration.
6. **No prompt, code, or transcript access.** Process names, argv markers, CPU counters, and hook events are the only inputs.
7. **Rapid requests stay serialized.** The last switch or timer request wins; two power operations must never interleave.

## Code style

- Swift 5 language mode, AppKit + SwiftUI, `@MainActor` for UI and services.
- Match the existing naming and file layout. Prefer small, testable types.
- Pure logic belongs in a testable type (for example `SafetyPolicy`, `PMSettingsProbe`, `AgentActivityResolver`).
- Keep comments about *why*, not *what*. Do not leave commented-out code.
- Add or update tests for behavior changes. The suite must stay green.

## Localization

The app ships in English and Spanish.

- User-visible strings live in `StillOn/Resources/Localizable.xcstrings`.
- Generate or refresh the catalog with `Tools/make_strings.py` after adding strings.
- Check both languages in **Settings ▸ General ▸ Language** before opening a pull request.

## Power-management changes

Changes to `PowerManager`, `PrivilegedHelperManager`, the helper daemon, or the XPC protocol need extra care:

- Explain the failure modes in the pull request.
- Test both paths: the `SMAppService` helper and the administrator-authorized fallback.
- Confirm that quitting, `kill -9`, and a reboot all end with `SleepDisabled 0`.
- Never broaden the helper’s allow-list beyond `pmset disablesleep`.

## Pull requests

Keep a pull request focused. Include:

- What changed and why.
- How it was tested (commands, macOS version, hardware if relevant).
- Screenshots for UI changes (Light and Dark Mode, English and Spanish).
- The test result line from `xcodebuild`.

By contributing, you agree that your contribution is licensed under the project’s [MIT License](LICENSE).
