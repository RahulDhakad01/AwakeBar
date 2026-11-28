#!/bin/zsh
# Builds, then runs the headless self-test on the arm64 slice and (if Rosetta exists) the x86_64 slice.
# Note: the brightness test briefly dims the built-in screen and restores it.
set -e
cd "$(dirname "$0")"
./build.sh
BIN=AwakeBar.app/Contents/MacOS/AwakeBar
echo; echo "=== arm64 ==="; $BIN --selftest
if arch -x86_64 /usr/bin/true 2>/dev/null; then echo; echo "=== x86_64 (Rosetta) ==="; arch -x86_64 $BIN --selftest
else echo "(Rosetta not installed — Intel slice not run)"; fi
