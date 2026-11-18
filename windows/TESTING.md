# Testing StillOn for Windows

Run these checks on the laptop you actually use. Firmware and Modern Standby
behavior vary by vendor, so a green check here is the only proof that closed-lid
protection works on that model.

## 1. First launch

- Install StillOn and open it from the tray.
- The popover says **Lid off** until the helper is installed.
- Open **Settings ▸ Power ▸ Install closed-lid support** and approve the UAC
  prompt.
- The card changes to **Closed-lid support ready** and the lid action shows
  **Do nothing** while protection is active.

## 2. Record the original lid action

Open an elevated PowerShell and note both values before testing:

```powershell
powercfg /query SCHEME_CURRENT SUB_BUTTONS LIDACTION
```

Look for `Current AC Power Setting Index` and `Current DC Power Setting Index`
(0 = do nothing, 1 = sleep, 2 = hibernate, 3 = shut down).

## 3. Timer and idle sleep

1. Pick a 15-minute timer.
2. Wait for the display to turn off.
3. Confirm the PC did not sleep: the agent is still running when you wake the
   display, and the timer is still counting down.
4. Let the timer expire. StillOn returns to **Inactive**.

## 4. Closed lid

1. Start a 15-minute timer and confirm the popover says **Active** with
   **Lid ready**.
2. Close the lid and wait at least three minutes.
3. Open the lid. The agent should have continued working and the timer should
   have advanced.
4. Stop protection. Run the `powercfg /query` command again and confirm both
   values match the originals from step 2.

If the machine sleeps anyway, it is likely using Modern Standby and ignoring the
lid action. See [Modern Standby](README.md#modern-standby).

## 5. Crash recovery

1. Start protection with the helper installed.
2. Kill `StillOn.exe` from Task Manager.
3. Wait three minutes (the helper lease is 120 seconds).
4. Run `powercfg /query SCHEME_CURRENT SUB_BUTTONS LIDACTION` and confirm the
   original values are back.
5. Launch StillOn again. It should start in **Inactive** with no stale session.

## 6. UAC cancellation

Remove the helper, then start closed-lid protection and cancel the UAC prompt.
The app must fall back to **Limited support**, keep the idle-sleep assertion, and
never claim that the lid is protected.

## 7. Battery and adapter

- Set the battery floor above the current level while on battery. Protection
  must be blocked or must stop.
- Enable **Require power adapter**, unplug the PC, and confirm protection is
  blocked.
- Plug it back in and confirm protection can start.

## 8. Uninstall

Use **Settings ▸ Apps ▸ StillOn ▸ Uninstall**. Then check:

```powershell
sc query StillOnHelper
powercfg /query SCHEME_CURRENT SUB_BUTTONS LIDACTION
Test-Path "$env:ProgramData\StillOn"
```

The service should be absent, the lid action restored, and no lock left behind.

## Logs

The helper writes a small rotating log:

```text
%ProgramData%\StillOn\helper.log
```

Include it with a bug report (review it first; it contains only power-setting
names and timestamps).
