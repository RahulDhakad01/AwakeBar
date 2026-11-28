#!/bin/zsh
# Builds the release zip + one-line installer. Free: no Apple Developer account needed.
#   REPO=yourname/awakebar ./package.sh   -> get.sh points at that GitHub repo's v1.0.0 release
set -e
cd "$(dirname "$0")"
VER="1.0.0"
./build.sh
rm -rf dist && mkdir -p dist
ditto -c -k --sequesterRsrc --keepParent AwakeBar.app "dist/AwakeBar-$VER.zip"
SHA=$(shasum -a 256 "dist/AwakeBar-$VER.zip" | awk '{print $1}')
URL="https://github.com/${REPO:-RahulDhakad01/AwakeBar}/releases/download/v$VER/AwakeBar-$VER.zip"
cat > dist/get.sh <<GET
#!/bin/bash
# AwakeBar installer. Downloads the release, verifies its checksum, installs to /Applications.
# Files fetched by curl are not quarantined, so macOS Gatekeeper does not block the app.
set -euo pipefail
URL="\${AWAKEBAR_URL:-$URL}"
SHA="$SHA"
DEST="\${AWAKEBAR_DEST:-/Applications}"
tmp="\$(mktemp -d)"; trap 'rm -rf "\$tmp"' EXIT
echo "Downloading AwakeBar $VER…"
curl -fsSL "\$URL" -o "\$tmp/AwakeBar.zip"
echo "\$SHA  \$tmp/AwakeBar.zip" | shasum -a 256 -c - >/dev/null || { echo "Checksum mismatch — aborting, nothing installed."; exit 1; }
ditto -x -k "\$tmp/AwakeBar.zip" "\$tmp"
pkill -x AwakeBar 2>/dev/null || true
rm -rf "\$DEST/AwakeBar.app"
ditto "\$tmp/AwakeBar.app" "\$DEST/AwakeBar.app"
xattr -dr com.apple.quarantine "\$DEST/AwakeBar.app" 2>/dev/null || true
[ -n "\${AWAKEBAR_NO_OPEN:-}" ] || open "\$DEST/AwakeBar.app"
echo "Installed. Look for the cup icon in your menu bar."
GET
chmod +x dist/get.sh

# --- DMG (drag-to-Applications installer) ---
rm -rf build/dmg && mkdir -p build/dmg
cp -R AwakeBar.app build/dmg/
ln -s /Applications build/dmg/Applications
cat > "build/dmg/READ ME FIRST.txt" <<'TXT'
AwakeBar - install
1. Drag AwakeBar onto the Applications folder.
2. Open AwakeBar from Applications. A cup icon appears in the menu bar.

If macOS says it "can't be opened" or is "damaged":
This free app isn't notarized by Apple. Do ONE of these:
  a) System Settings > Privacy & Security > scroll down > "Open Anyway" > enter your password.
  b) Or open Terminal and run:
     xattr -dr com.apple.quarantine /Applications/AwakeBar.app

AwakeBar needs no special permissions. macOS asks for your password only if you turn on
"Stay awake with lid closed". Requires macOS 13 or later (Apple Silicon or Intel).
Uninstall: quit AwakeBar and delete it from Applications.
TXT
rm -f "dist/AwakeBar-$VER.dmg"
hdiutil create -volname "AwakeBar $VER" -srcfolder build/dmg -ov -format UDZO "dist/AwakeBar-$VER.dmg" >/dev/null
echo "DMG SHA-256: $(shasum -a 256 "dist/AwakeBar-$VER.dmg" | awk '{print $1}')"
cp uninstall.sh dist/uninstall.sh
echo "SHA-256: $SHA"; ls -la dist
