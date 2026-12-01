#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Darwin ]] || { echo "macOS required" >&2; exit 1; }
swift build -c release
bin="$(swift build -c release --show-bin-path)"
app="$PWD/.build/WinMacNav.app"
mkdir -p "$app/Contents/MacOS"
cp "$bin/WinMacNav" "$app/Contents/MacOS/WinMacNav"
cp packaging/Info.plist "$app/Contents/Info.plist"
codesign --force --sign "${WINMACNAV_SIGN_IDENTITY:--}" --identifier com.openitstudios.winmacnav "$app"
echo "$app"
