#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

label=com.openitstudios.winmacnav.keyboard-preset
domain="gui/$(id -u)"
job="$domain/$label"
agent="$HOME/Library/LaunchAgents/$label.plist"
support="$HOME/Library/Application Support/WinMacNav"
executable="$support/apply-keyboard-preset"

unload_agent() {
    if launchctl print "$job" >/dev/null 2>&1; then
        launchctl bootout "$job"
    fi
}

if [[ "${1:-}" == "--uninstall" && $# == 1 ]]; then
    unload_agent
    for file in "$agent" "$executable"; do
        if [[ -e "$file" ]]; then unlink "$file"; fi
    done
    exit 0
fi
if [[ $# != 0 ]]; then
    echo "Usage: bash scripts/install-keyboard-preset.sh [--uninstall]" >&2
    exit 2
fi

launchctl print "$domain/com.openitstudios.winmacnav.autostart" >/dev/null 2>&1 || {
    echo "Load the WinMacNav autostart agent before installing the keyboard preset." >&2
    exit 1
}

swift build -c release --product WinMacNavKeyboardPreset
bin="$(swift build -c release --show-bin-path)"
plist="$(mktemp)"
trap 'unlink "$plist"' EXIT
cp "packaging/$label.plist" "$plist"
plutil -replace ProgramArguments.0 -string "$executable" "$plist"
plutil -lint "$plist"

mkdir -p "$support" "$(dirname "$agent")"
unload_agent
install -m 755 "$bin/WinMacNavKeyboardPreset" "$executable"
install -m 644 "$plist" "$agent"
launchctl bootstrap "$domain" "$agent"
