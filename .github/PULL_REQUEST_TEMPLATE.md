## Summary

<!-- What does this change and why? -->

## Type of change

- [ ] Bug fix
- [ ] New feature
- [ ] Agent integration
- [ ] Power management / helper
- [ ] UI or localization
- [ ] Documentation or tooling

## Testing

<!-- Commands you ran, macOS version, hardware, and anything you tested by hand. -->

```bash
xcodebuild -scheme StillOn -destination 'platform=macOS' test
```

- [ ] The full macOS test suite passes (`xcodebuild`).
- [ ] The Windows test suite passes (`dotnet test windows/StillOn.Windows.sln -c Release`), if Windows changed.
- [ ] I tested both Light and Dark Mode (if the UI changed).
- [ ] I tested English and Spanish (if strings changed).
- [ ] Quitting and `kill -9` leave `SleepDisabled 0` (if power management changed).

## Screenshots

<!-- For UI changes, include before/after images. -->

## Checklist

- [ ] Power changes still go through `AutomationManager`.
- [ ] No new network code, telemetry, or third-party dependency.
- [ ] Documentation is updated where needed.
