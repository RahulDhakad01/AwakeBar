# AwakeBar for Windows (beta)

Windows 10 (1809) or later, 64-bit. Not yet tested on a physical laptop.

## Install
1. Download `AwakeBar-Setup-1.0.0.exe` from this repository's Releases page (until a release is published, from the latest "Windows build" run under Actions).
2. Run it. The installer is not code-signed yet, so Windows may show "Windows protected your PC": choose **More info**, then **Run anyway**. Only do this if you downloaded it from this repository.
3. No administrator rights are needed. AwakeBar appears next to the clock (or under the **^** arrow).

A portable zip (no installation) is also provided. Uninstalling restores any power setting AwakeBar changed.

## Differences from the Mac version
- On battery, many laptops end keep-awake requests a few minutes after the sleep timeout. Plug in for long tasks.
- "Screen Off" is hidden on Modern Standby PCs; "Dim" is hidden if the screen has no brightness control.
- Lid-closed mode applies while plugged in only.
- No wake-alert options and no overheat stop.

## Test checklist for a real laptop
- [ ] Install, first-run window, tray icon and pinning
- [ ] Keep awake past the sleep timeout, plugged in and on battery
- [ ] Lid closed with lid mode on; then off; then after ending the process in Task Manager
- [ ] Dim, Black and (if shown) Off, with and without an external monitor
- [ ] Light and dark theme, 150% scaling, taskbar moved
- [ ] Open at login after a restart
- [ ] Uninstall restores the lid setting

## Build
`dotnet test windows/AwakeBar.Tests` then `dotnet publish windows/AwakeBar.App -c Release -r win-x64 --self-contained`. See `.github/workflows/windows.yml`.
