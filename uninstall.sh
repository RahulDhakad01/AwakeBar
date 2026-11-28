#!/bin/bash
# Removes AwakeBar and any setting it may have left on. Safe to run more than once.
pkill -x AwakeBar 2>/dev/null || true
rm -rf /Applications/AwakeBar.app
defaults delete local.awakebar 2>/dev/null || true
echo "Turning lid-closed mode off (asks for your password if it was on)…"
if pmset -g | grep -Eq '^\s*SleepDisabled\s+1'; then sudo pmset -a disablesleep 0; fi
echo "AwakeBar removed. If it was set to open at login, also remove it in System Settings → General → Login Items."
