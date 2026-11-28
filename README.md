# AwakeBar

A small macOS menu-bar app that keeps your Mac awake and reachable (e.g. to use an AI coding tool or another app from your phone), with Normal / Dim / Black / Off screen modes.

- **Requires:** macOS 13+, Apple Silicon (M1–M5) or Intel. Universal binary.
- **Build:** `./build.sh`  **Install:** `./install.sh`  **Test:** `./run_tests.sh`  **Share:** `REPO=you/awakebar ./package.sh` → `dist/` (zip, get.sh, uninstall.sh) — see `docs/INSTALL.md`
- **Layout:** `Sources/Engine.swift` (logic, no UI) · `Sources/Views.swift` (SwiftUI popover + About) · `Sources/SelfTest.swift` · `Sources/main.swift`
- Dev helpers: `AwakeBar --selftest`, `AwakeBar --render <dir>` (UI screenshots).
- Full in-app help: menu-bar icon → *About & help*.
See `docs/SECURITY.md` and `docs/CHECKLIST.md`.

## Windows
A Windows beta lives in [`windows/`](windows/README.md).
