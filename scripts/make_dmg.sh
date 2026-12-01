#!/bin/bash
# DMG oluştur: scripts/make_dmg.sh (önce build.sh)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$ROOT/Resources/Info.plist")"
APP="$ROOT/build/LMB.app"
[ -d "$APP" ] || "$ROOT/scripts/build.sh"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
DMG="$ROOT/build/LMB-$VER.dmg"
hdiutil create -volname "LMB" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo "Hazır: $DMG"
