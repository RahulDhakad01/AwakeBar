# AwakeBar security review (v1.0.0)

## Attack surface
| Area | Finding | Status |
|---|---|---|
| Network | No networking APIs used; no telemetry, no updater, no web views. | OK |
| Data stored | 3 values in UserDefaults (duration, battery %, saved brightness). No personal data. | OK |
| Privileged action | Only "Stay awake with lid closed" elevates, via `osascript … with administrator privileges` running a **fixed** `pmset -a disablesleep 0/1` string. The only interpolated value is the literal 0 or 1 — no user input reaches a shell. | OK, see limits |
| Password handling | The macOS system dialog collects it; the app never sees or stores it. | OK |
| Persistent system change | `disablesleep` survives reboot. Mitigations: auto-revert on quit, red banner if left on, About page shows the manual reset command. If the app is force-killed while it's on, the setting stays until turned off. | Mitigated |
| Private API | `DisplayServices` (undocumented) used via `dlopen` for brightness. Fails closed (features disabled if symbols missing). Prevents App Store distribution. | Accepted |
| Sandbox | Not sandboxed (needs IOKit power assertions + pmset + private framework). Hardened Runtime is on. | Accepted |
| Code signing | Ad-hoc signature only. No Developer ID, not notarized → Gatekeeper warns other users. | **Open** |
| Black cover | Click/any key dismisses; recreated on display changes; cleared on quit. Worst case it is a black window, not a lock screen — it does not hide the macOS login/lock screen and is not a security feature. | OK |
| Single instance | Second launch exits. | OK |

## Things that are NOT protected
- Anyone with physical access can click the black cover away. Don't treat it as a screen lock — use macOS lock (⌃⌘Q) if you leave the Mac unattended and the Mac is awake.
- Keeping a Mac awake and online while unattended widens exposure (remote tools, Wi-Fi). Pair with a lock screen and Find My.

## Recommended before wide distribution
1. Apple Developer ID signing + notarization (US$99/yr).
2. Replace the osascript prompt with an `SMAppService` privileged helper (cleaner prompt, tighter scope).
3. Independent review of the helper's XPC interface once it exists.
