# Install AwakeBar (free)

> macOS release files are not uploaded yet, so the download links below work only after a Mac release is published. Windows: see [windows/README.md](../windows/README.md).

**Requires:** macOS 13 or later · Apple Silicon (M1–M5) or Intel · no account, no payment.

## Option A — one line in Terminal (recommended, no warnings)
Open **Terminal** and paste:
```bash
curl -fsSL https://github.com/RahulDhakad01/AwakeBar/releases/latest/download/get.sh | bash
```
It downloads the app, checks its checksum, installs it to Applications and opens it. Because Terminal downloads aren't "quarantined", macOS doesn't block it.

## Option B — download the zip
1. Download `AwakeBar-1.0.0.zip` and double-click it, then drag **AwakeBar** to Applications.
2. Open it. If macOS says it **can't be opened** or is **damaged**, that's because this free app isn't notarized by Apple. Do **one** of:
   - **System Settings → Privacy & Security →** scroll down → **Open Anyway** next to AwakeBar → enter your password.
   - Or in Terminal: `xattr -dr com.apple.quarantine /Applications/AwakeBar.app`

## First run
Click the cup icon in the menu bar → flip **Keep Mac awake**. No permissions are required. macOS asks for your password only if you enable *Stay awake with lid closed*.

## Uninstall
```bash
curl -fsSL https://github.com/RahulDhakad01/AwakeBar/releases/latest/download/uninstall.sh | bash
```
Or quit AwakeBar and delete it from Applications. If lid mode was on: `sudo pmset -a disablesleep 0`.

## Why isn't it on the App Store / double-click clean?
Apple charges US$99/year for the signing needed to skip the warning. AwakeBar is free and open source, so it uses the free routes above instead. Every release publishes a SHA-256 checksum, and the full source is in the repository.
