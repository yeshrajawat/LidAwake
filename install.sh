#!/bin/bash
# Installs (or updates) LidAwake from the latest GitHub release into /Applications.
# Usage: curl -fsSL https://raw.githubusercontent.com/yeshrajawat/LidAwake/main/install.sh | bash
set -euo pipefail

URL="https://github.com/yeshrajawat/LidAwake/releases/latest/download/LidAwake.zip"
DEST="/Applications/LidAwake.app"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Downloading LidAwake…"
curl -fsSL "$URL" -o "$TMP/LidAwake.zip"
ditto -x -k "$TMP/LidAwake.zip" "$TMP"

pkill -x LidAwake 2>/dev/null || true
rm -rf "$DEST"
mv "$TMP/LidAwake.app" "$DEST"
xattr -cr "$DEST"          # not notarized: clear the download quarantine flag

open "$DEST"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$DEST/Contents/Info.plist")
echo "LidAwake $VERSION installed in /Applications. Look for the ☕ cup in your menu bar."
