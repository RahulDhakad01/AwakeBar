# AwakeBar for Windows — plan

Status: first beta in `windows/`; not yet tested on a physical laptop.

## Goal
The same app for Windows 10/11 laptops: easy to install, no confusing warnings or admin prompts where avoidable, and honest about what a given laptop can't do.

## Where Windows differs from Mac (this shapes the design)
| Topic | What it means | Plan |
|---|---|---|
| Battery + Modern Standby | Keep-awake requests are ended 5 minutes after the sleep timeout on battery ([Microsoft](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-powersetrequest)). | Say so in the app; show a "plug in to stay awake" banner on battery. |
| Lid close / power button | Keep-awake requests do not block user-initiated sleep ([Microsoft](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-setthreadexecutionstate)). | Lid mode changes the power plan's lid action, saves the old value, restores it on off, quit and next launch after a crash. Verify whether admin rights are needed. Some laptops hide or lock this setting: detect and explain. |
| "Screen Off" | On Modern Standby laptops, turning the display off may start standby (to verify on hardware). | Detect the standby type; hide "Off" where unsafe and offer Black. |
| Brightness (Dim) | Works through WMI on most built-in panels, usually not external monitors. | Hide Dim when unsupported. |
| Wake alerts (Peek etc.) | The Mac behaviour depends on notifications waking the display; Windows differs. | Leave out of 1.0 unless hardware testing shows a need. |
| Overheat stop | No dependable general API. | Leave out and say so; keep the battery guard. |
| Tray icon | Windows 11 tucks new icons into the overflow (^) menu. | First launch opens the window and shows how to pin the icon. Opening the app again also shows it. |

## Technology
**C# / .NET with WPF, Fluent style**, published self-contained (nothing else to install). Cost: a download of roughly 60–150 MB, versus 2 MB on Mac. Building it on this Mac is unproven, so the reliable build and test machine is a free GitHub Actions Windows runner.

## UI/UX
- Flyout beside the tray, correct for any taskbar position, monitor and 100–300% scaling.
- Same layout as the Mac app: status, big switch, duration chips, screen tiles, options, About & Help.
- Follows Windows light/dark and accent colour; keyboard and Narrator support.
- Unsupported features are hidden or explained, never silently failing. Recent activity log as on Mac.

## Install and trust ([Microsoft's comparison](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options))
| Route | Cost | What the user sees |
|---|---|---|
| **Microsoft Store (MSIX)** — recommended | Free (individual accounts reportedly free; confirm at sign-up) | No SmartScreen warning, automatic updates |
| Direct installer, unsigned | Free | Strong SmartScreen block; some company PCs refuse it |
| Direct installer, SignPath Foundation signing | Free for qualifying open-source projects | Signed; warnings can persist until reputation builds |

The Store needs your own Microsoft account and ID verification. Whether Store certification accepts the lid-setting change is unverified.

## Phases and "done" criteria
1. **Setup:** project in `AwakeBar/windows/`, CI build on Windows. Done: a downloadable build from CI.
2. **Engine:** keep-awake, timer, battery guard, lid mode with restore, brightness, black cover, log. Done: automated tests pass on CI.
3. **UI:** tray + flyout, first run, About. Done: screenshots reviewed at 100/150/200% in light and dark.
4. **Package:** per-user installer, clean uninstall (restores lid setting), MSIX. Done: install/uninstall verified on CI.
5. **Real-laptop testing:** required before sharing.
6. **Publish:** Store submission.

## Real-laptop checklist
Windows 11 and 10 · plugged in and battery · lid mode on/off/after crash · sleep type (Modern Standby vs S3) · Dim and Black with an external monitor · tray pinning · SmartScreen/antivirus · reboot with open-at-login · uninstall restores settings.

## Limits of what can be promised
CI can't close a lid, drain a battery or judge how the UI feels. Without a real Windows laptop the app would be untested where it matters.
