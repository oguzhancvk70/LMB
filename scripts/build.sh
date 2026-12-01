#!/bin/bash
# LMB.app derle: scripts/build.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
swift build -c release --arch arm64 2>&1 | tail -3
BIN="$(swift build -c release --arch arm64 --show-bin-path)"
APP="$ROOT/build/LMB.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/LMB" "$APP/Contents/MacOS/LMB"
cp "$BIN/lmbd" "$BIN/lmbctl" "$APP/Contents/Resources/"
cp Resources/install-helper.sh Resources/uninstall-helper.sh Resources/com.oguzhancevik.lmb.helper.plist Resources/AppIcon.icns "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
chmod 0755 "$APP/Contents/Resources/"*.sh "$APP/Contents/Resources/lmbd" "$APP/Contents/Resources/lmbctl"
codesign --force --sign - --identifier com.oguzhancevik.lmb.helper "$APP/Contents/Resources/lmbd"
codesign --force --sign - --identifier com.oguzhancevik.lmb.ctl "$APP/Contents/Resources/lmbctl"
codesign --force --deep --sign - "$APP"
codesign --verify --deep "$APP"
echo "Hazır: $APP"
