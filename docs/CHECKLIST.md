# Professional-app checklist — AwakeBar v1.0.0

Legend: ✅ done & verified · 🟡 done, not fully verified · ❌ not done

## Product & UX
- ✅ Clear single purpose, one-click primary action
- ✅ Light and dark mode (rendered and checked)
- ✅ In-app About / help: features, remote-use steps, privacy, limits, troubleshooting
- ✅ Safe defaults (login item off, battery guard 20%, nothing changes until clicked)
- ✅ Always reversible: quit restores brightness, lid mode, and sleep
- 🟡 Accessibility: labels on main controls; VoiceOver and Dynamic Type not tested
- ❌ Localization (English only)
- ❌ Global keyboard shortcut / Shortcuts app support

## Correctness & testing
- ✅ 24 automated self-checks (assertions via `pmset -g assertions`, timer, battery guard, overlay, brightness round-trip, cleanup)
- ✅ Passed on arm64 (this Mac, macOS 26.4.1)
- 🟡 Intel slice passed only under Rosetta on Apple Silicon, not on real Intel hardware
- ❌ Not yet tested: other macOS versions (13–15), other M-series chips, external monitors, multiple Spaces/full-screen apps, lid-closed mode (needs password), real sleep/wake cycle
- ❌ No UI tests on the live popover (only rendered screenshots)

## Compatibility
- ✅ Universal binary (arm64 + x86_64), min macOS 13
- ✅ No chip-specific code, so M1–M5 behave the same in theory; 🟡 only one chip tested
- 🟡 Dim uses an undocumented API — may break in a future macOS

## Security & privacy
- ✅ No network, no telemetry, no secrets (see SECURITY.md)
- ✅ Hardened Runtime
- ❌ Developer ID signing and notarization (costs US$99/yr — skipped; free install route used instead, see INSTALL.md)
- ❌ Sandbox (not feasible with current features)

## Distribution & operations
- ✅ Reproducible scripts: build, install, test, package (zip + checksum-verified one-line installer), uninstall
- ✅ Installer tested: checksum verified, tampered file rejected, no quarantine flag, signature valid, self-test passes on installed copy
- ✅ First-run welcome, no permissions required, login-item approval guidance
- ✅ Versioned (1.0.0 / build 1), app icon, bundle metadata
- ❌ Auto-update (e.g. Sparkle), crash reporting, release notes page
- ✅ MIT licence · ❌ support contact, website
- ❌ CI (build + self-test on every commit) and git repo
- ❌ Uninstall instructions (delete app; run `sudo pmset -a disablesleep 0` if lid mode was on)

## Before giving it to other people (minimum)
1. Test on a second Mac and on macOS 14/15.
2. Sign + notarize, or tell users to right-click → Open.
3. Add a licence and a support contact.
