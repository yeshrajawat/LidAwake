#!/bin/zsh
# Builds LidAwake.app as a universal binary (Apple Silicon + Intel) and zips it.
set -e
cd "$(dirname "$0")"
APP=LidAwake.app
rm -rf "$APP" build LidAwake.zip
mkdir -p build "$APP/Contents/MacOS"
swiftc -O -target arm64-apple-macos13.0  main.swift -o build/LidAwake-arm64
swiftc -O -target x86_64-apple-macos13.0 main.swift -o build/LidAwake-x86_64
lipo -create build/LidAwake-arm64 build/LidAwake-x86_64 -output "$APP/Contents/MacOS/LidAwake"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"
ditto -c -k --keepParent "$APP" LidAwake.zip
rm -rf build
echo "Built $(pwd)/$APP and LidAwake.zip"
