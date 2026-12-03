#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Darwin ]] || { echo "macOS required" >&2; exit 1; }

# Stable, canonical location and signing identity matter for TCC permissions.
plutil -lint packaging/Info.plist packaging/com.openitstudios.winmacnav.autostart.plist
swift build -c release --product WinMacNav
bin="$(swift build -c release --show-bin-path)"
app="$PWD/.build/WinMacNav.app"
mkdir -p "$app/Contents/MacOS"
cp "$bin/WinMacNav" "$app/Contents/MacOS/WinMacNav"
cp packaging/Info.plist "$app/Contents/Info.plist"
chmod 755 "$app/Contents/MacOS/WinMacNav"
cmp "$bin/WinMacNav" "$app/Contents/MacOS/WinMacNav"
codesign --force --sign "${WINMACNAV_SIGN_IDENTITY:--}" --identifier com.openitstudios.winmacnav "$app"
codesign --verify --strict --verbose=2 "$app"
echo "$app"
