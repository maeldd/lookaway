#!/usr/bin/env bash
# Compile Lookaway et assemble build/Lookaway.app (signature ad hoc).
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Lookaway"

APP=build/Lookaway.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Lookaway"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

codesign --force --sign - --options runtime --entitlements Resources/Lookaway.entitlements "$APP"
echo "OK : $APP"
