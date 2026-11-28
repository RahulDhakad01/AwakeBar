#!/bin/zsh
# Copies AwakeBar to /Applications and clears the download quarantine flag.
set -e
cd "$(dirname "$0")"
[ -d AwakeBar.app ] || ./build.sh
pkill -x AwakeBar 2>/dev/null || true
# Wait for the old copy to exit, otherwise macOS refuses to relaunch it.
for i in {1..50}; do pgrep -x AwakeBar >/dev/null || break; sleep 0.1; done
rm -rf /Applications/AwakeBar.app
cp -R AwakeBar.app /Applications/
xattr -dr com.apple.quarantine /Applications/AwakeBar.app 2>/dev/null || true
open /Applications/AwakeBar.app
echo "Installed to /Applications/AwakeBar.app"
