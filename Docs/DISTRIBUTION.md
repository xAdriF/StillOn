# Distribution, signing and notarization

StillOn is distributed **outside the Mac App Store**, as a signed and notarized
`.app` (or a DMG you build around it). This document explains why, and the exact
steps.

## Why not the Mac App Store

| Requirement | App Store | StillOn |
|---|---|---|
| App Sandbox | Mandatory | Incompatible: the app inspects the user’s own CLI processes |
| Privileged helper (LaunchDaemon) | Not permitted | Required for closed-lid protection |
| Process enumeration / argv | Restricted | Core of agent detection |

A sandboxed build could offer idle-sleep prevention only. Since the product’s
promise is closed-lid operation, Developer ID distribution is the correct choice.

## Local development build

```bash
Tools/build.sh release
open build/Build/Products/Release/StillOn.app
```

- Signed ad-hoc (`codesign -s -`), universal.
- `SMAppService.daemon` cannot register without a Team ID; StillOn automatically
  uses the administrator-authorized helper path and reports this in
  **Settings ▸ About ▸ Privileged channel**.
- Gatekeeper on another Mac will warn about an unsigned app; this build is for
  the machine that built it.

## Production signing

1. Join the Apple Developer Program and create a **Developer ID Application**
   certificate.
2. Set your team:

   ```bash
   TEAM_ID=ABCDE12345 Tools/build.sh archive
   ```

   The script archives with `DEVELOPMENT_TEAM`, hardened runtime enabled, then
   exports using `Packaging/ExportOptions.plist` (`method: developer-id`).

3. Verify the signature and the helper:

   ```bash
   codesign --verify --deep --strict --verbose=2 build/export/StillOn.app
   codesign -dv --entitlements - build/export/StillOn.app
   codesign -dv build/export/StillOn.app/Contents/Library/LaunchDaemons/com.stillon.helper
   ```

   The app and the helper must share the same Team ID. The helper is **not**
   sandboxed and has no entitlements; only the hardened runtime flag is used.

## Notarization

```bash
ditto -c -k --keepParent build/export/StillOn.app build/StillOn.zip

xcrun notarytool submit build/StillOn.zip \
  --keychain-profile "AC_PASSWORD" \
  --wait

xcrun stapler staple build/export/StillOn.app
spctl --assess --type execute --verbose=4 build/export/StillOn.app
```

Create the keychain profile once:

```bash
xcrun notarytool store-credentials "AC_PASSWORD" \
  --apple-id "you@example.com" \
  --team-id "ABCDE12345" \
  --password "app-specific-password"
```

Notes:

- The helper inside `Contents/Library/LaunchDaemons` is covered by the app’s
  signature and must be signed with the same certificate; Xcode does this when
  `CODE_SIGN_STYLE=Automatic` and a team is set.
- `SMAppService` requires the daemon to be signed and to live in the bundle.
  After notarization, first launch asks the user to approve the background item
  in **System Settings ▸ General ▸ Login Items & Extensions**.

## Windows artifacts

The Windows app is built with .NET 8 and Avalonia. See
[windows/README.md](../windows/README.md) for the full build and packaging steps.
The release workflow runs `windows/build.ps1` on a Windows runner, which
produces:

- `StillOn-1.0.0-win-x64.zip` — portable, self-contained.
- `StillOn-1.0.0-x64-setup.exe` — Inno Setup installer.

The installer requires administrator rights; the app itself asks for approval
again only when the user installs closed-lid support. To sign the binaries, add
`signtool` with an Authenticode certificate to the Windows release job. Without
it, SmartScreen shows a warning.

## Packaging a DMG

```bash
Tools/build.sh release
Tools/package.sh
```

`Tools/package.sh` writes `dist/StillOn-1.0.0.zip` and `dist/StillOn-1.0.0.dmg`
(the DMG contains the app and an `Applications` shortcut). For a notarized
release, sign and notarize both files:

```bash
codesign --sign "Developer ID Application: Your Name (ABCDE12345)" dist/StillOn-1.0.0.dmg
xcrun notarytool submit dist/StillOn-1.0.0.dmg --keychain-profile AC_PASSWORD --wait
xcrun stapler staple dist/StillOn-1.0.0.dmg
```

## GitHub Releases

The repository ships three workflows:

- `.github/workflows/ci.yml` builds and tests the macOS app.
- `.github/workflows/windows-ci.yml` builds, tests, and packages the Windows app.
- `.github/workflows/release.yml` builds both platforms and publishes the DMG,
  Windows installer, portable ZIPs, and `SHA256SUMS.txt` when a `v*` tag is
  pushed.

Publishing a release:

```bash
# Bump MARKETING_VERSION in the Xcode project first.
git tag v1.0.0
git push origin main --tags
```

The tag must match `MARKETING_VERSION`, or the release workflow stops before
publishing. Without signing secrets the artifacts are ad-hoc signed; macOS will
ask the user to confirm the first launch. To publish notarized artifacts,
configure a Developer ID and add the notarization step before `gh release
create`.

## Versioning

- `MARKETING_VERSION` — user-visible version (`1.0.0`).
- `CURRENT_PROJECT_VERSION` — build number, increment per release.
- The helper reports its own version over XPC; after an update, removing and
  reinstalling the helper from Settings ▸ Power replaces the binary in
  `/Library/PrivilegedHelperTools`.

## Uninstall

`Tools/uninstall.sh` removes the daemon, helper, runtime state, preferences and
app. It also runs `pmset -a disablesleep 0`, which is the expected behaviour when
the user is removing the tool that owns that setting.

## Checklist for a release

- [ ] `xcodebuild … test` — 62/62 passing.
- [ ] Universal Release build (`lipo -info` shows `x86_64 arm64`).
- [ ] `--diagnostics` shows a team-signed status.
- [ ] Install the helper on a clean Mac; approve the background item.
- [ ] Physical lid-close test passes (see [TESTING](TESTING.md)).
- [ ] Uninstall leaves `pmset -g` without `SleepDisabled` and no launchd job.
- [ ] `Tools/package.sh` produces both files.
- [ ] Notarization ticket stapled; `spctl --assess` succeeds.
- [ ] GitHub release contains the macOS ZIP/DMG, the Windows installer/ZIP, and
      checksums.
- [ ] Windows installer is signed with Authenticode when a certificate is available.
