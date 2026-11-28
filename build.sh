#!/bin/zsh
# Builds a universal (Apple Silicon + Intel) AwakeBar.app
set -e
cd "$(dirname "$0")"
VER="1.0.0"; BUILD="1"
APP=AwakeBar.app
rm -rf $APP build && mkdir -p build $APP/Contents/MacOS $APP/Contents/Resources
SRC=(Sources/Engine.swift Sources/Views.swift Sources/SelfTest.swift Sources/main.swift)
for ARCH in arm64 x86_64; do
  swiftc -O -swift-version 5 -target $ARCH-apple-macos13.0 "${SRC[@]}" -o build/AwakeBar-$ARCH
done
lipo -create build/AwakeBar-arm64 build/AwakeBar-x86_64 -output $APP/Contents/MacOS/AwakeBar
sed -e "s/__VER__/$VER/" -e "s/__BUILD__/$BUILD/" Info.plist > $APP/Contents/Info.plist
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns $APP/Contents/Resources/
codesign --force --options runtime --sign - $APP
echo "Built $(pwd)/$APP  [$(lipo -archs $APP/Contents/MacOS/AwakeBar)]"
