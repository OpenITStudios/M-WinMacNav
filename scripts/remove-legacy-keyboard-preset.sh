#!/bin/bash
set -euo pipefail
[[ "$(uname -s)" == Darwin ]] || { echo "macOS required" >&2; exit 1; }
[[ $# == 0 ]] || { echo "Usage: bash scripts/remove-legacy-keyboard-preset.sh" >&2; exit 2; }
label=com.openitstudios.winmacnav.keyboard-preset
job="gui/$(id -u)/$label"
agent="$HOME/Library/LaunchAgents/$label.plist"
executable="$HOME/Library/Application Support/WinMacNav/apply-keyboard-preset"
if launchctl print "$job" >/dev/null 2>&1; then
    launchctl bootout "$job"
fi
if launchctl print "$job" >/dev/null 2>&1; then
    echo "Legacy keyboard preset still loaded; no files removed." >&2
    exit 1
fi
for file in "$agent" "$executable"; do
    if [[ -e "$file" || -L "$file" ]]; then unlink "$file"; fi
done
echo "Legacy helper removed. Modifier and screenshot settings were not changed."
