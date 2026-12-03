# M-WinMacNav

First-party Windows-like daily navigation for macOS using Swift and Apple frameworks. A narrowly scoped read-only CPU sensor adapter is the sole undocumented API exception. No third-party runtime utilities or packages. Native titlebar controls remain unchanged.

## Source development
For the prepared, non-destructive macOS validation sequence and acceptance checklist, see [Local validation](docs/local-validation.md).

See [architecture](docs/architecture.md), [input](docs/input-foundation.md), [system navigation](docs/system-navigation.md), [window actions](docs/window-engine.md), [switcher](docs/window-switcher.md), [Finder](docs/finder-clipboard.md) and [settings](docs/settings.md).

Packaging source: `bash scripts/package-app.sh` on an authorized macOS local host, producing `.build/WinMacNav.app` with stable bundle identifier `com.openitstudios.winmacnav`. Optional `WINMACNAV_SIGN_IDENTITY` allows consistent Developer ID signing; an ad-hoc signature does not guarantee Accessibility/Input Monitoring permission persistence. Keep the app at one stable path and do not assume repeated ad-hoc rebuilding preserves macOS permissions.

The Apple silicon build was packaged, installed and started on macOS 27.2.1. The installed app's keyboard event tap was confirmed active. That evidence applies to the earlier installed build, not the current source. Live end-to-end coverage of individual shortcuts remains incomplete. Alt+Tab now collects windows off the main run loop with a soft time budget; slow or excess windows may be omitted.

Daily scope: native mouse, common GUI editing, Win+Shift+S to clipboard, basic window/Finder/browser navigation. Finder file move: Ctrl+C then Ctrl+Shift+V. Original mapped key events are replaced, not duplicated; unmapped shortcuts remain native. The app itself leaves shortcut preferences to macOS.

Finder uses native context menus. Delete and Backspace map to Move to Trash, F2 to Rename, and Enter to Open in recognized file-list focus. Ctrl+Shift+N creates a folder using Finder's native shortcut. Unknown focus passes through.

## Quick Information

The existing menu bar item automatically displays a native thermometer icon, CPU temperature and estimated available RAM in decimal GB. Keyboard mapping state remains in the tooltip. No configuration, extra permissions, helper process, graph or history. It refreshes every five seconds (one-second timer tolerance) using separate bounded utility work items for RAM and temperature, even when keyboard mapping is off. Sampling pauses during sleep and resumes on wake; a stalled temperature read cannot stop RAM refresh. The icon and font are reused. The latest successful readings are rounded to whole degrees Celsius and one decimal GB. Numeric values and indicator levels are compared before formatting; the title is rebuilt only when a rounded value, level or data availability changes.

CPU uses the hottest recognized Apple Silicon pACC/eACC sensor through a narrowly isolated, read-only undocumented IOHID adapter inspired by [Hot](https://github.com/macmade/Hot). Unknown sensors, Intel, or missing symbols display N/A; public thermal state remains available in the tooltip. Green/orange/red are display hints (75°C / 90°C, or OS thermal state), not hardware safety limits. RAM uses Mach VM statistics; the estimate excludes swap and is not Activity Monitor memory pressure. Orange below 20% available, red below 10%; public memory-pressure notifications can escalate the color; temperature and capacity color recovery use a small 2°C / 2-percentage-point hysteresis to reduce flicker; unavailable data is neutral unless the OS reports thermal stress. The tooltip identifies the values and mapping state. No sensor history or external transmission. Current native compatibility and overhead are not measured.

## Keyboard setup

Use the default macOS modifier settings (recommended). WinMacNav translates only supported shortcuts; it does not change system or per-device modifier settings. If all keyboards already have Command and Control swapped in macOS, select **Use swapped Command and Control** in the WinMacNav menu, then **Enable keyboard mapping**. The option changes incoming shortcut interpretation only, is saved locally, and does not change macOS settings. Mixed modifier layouts and arbitrary per-device remapping are not supported; use the same layout on all keyboards.

Keep the native **Copy picture of selected area to the clipboard** shortcut at **Command+Control+Shift+4** in System Settings → Keyboard → Keyboard Shortcuts → Screenshots. WinMacNav translates Win+Shift+S to this chord in either layout. Other unmapped input is passed through according to the actual macOS layout.

When WinMacNav is closed, start it with mapping enabled using `open -a WinMacNav --args --enable`, or select **Enable keyboard mapping** from the menu. Both paths require Accessibility and Input Monitoring.

Windows-like Desktop Setup provides native settings guidance for keeping the menu bar visible, Stage Manager and Hot Corners. Existing Dock backup/restore covers only the six app-managed Dock keys; manual settings must be restored manually.

## Keep WinMacNav running

The optional [LaunchAgent](packaging/com.openitstudios.winmacnav.autostart.plist) starts WinMacNav at login and relaunches it after unsuccessful exit. Quit exits normally and stays closed until the next login or explicit launch. An advisory per-user lock prevents simultaneous new-version instances. It uses macOS launchd and runs the same WinMacNav executable with `--enable`. Install the app in `/Applications/WinMacNav.app`, grant Accessibility and Input Monitoring, and quit any manually started WinMacNav instance before loading the agent.

```sh
label=com.openitstudios.winmacnav.autostart
mkdir -p "$HOME/Library/LaunchAgents"
install -m 644 "packaging/$label.plist" "$HOME/Library/LaunchAgents/$label.plist"
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/$label.plist"
```

To disable automatic launching, unload it with `launchctl bootout "gui/$(id -u)/com.openitstudios.winmacnav.autostart"` and move its plist out of `~/Library/LaunchAgents`. The agent was verified on macOS 27.2.1 by stopping WinMacNav and observing it restart with its keyboard event tap active.

The main app owns event-tap recovery. It makes one recovery attempt per 30-second cooldown after a timeout only when no mapped key sequence is active and permissions remain available. Explicit disable and other failures stay off until manually enabled (within the running app). The launchd job starts with `--enable` after unsuccessful exit or login. Replace the old installed LaunchAgent plist during upgrade to apply the new restart policy.

### Migrate an existing keyboard preset installation

Before replacing an installed older build, stop keyboard mapping and remove the retired helper using this explicit one-time command:

```sh
bash scripts/remove-legacy-keyboard-preset.sh
```

This unloads only the old keyboard-preset LaunchAgent and removes its installed plist and executable. It does not touch the main autostart job, app bundle, Dock backup, or modifier preferences.

For the recommended default layout, restore the intended Command and Control mappings in **System Settings → Keyboard → Keyboard Shortcuts → Modifier Keys** for each previously configured keyboard (use Restore Defaults only if you want to reset all its modifier mappings). The old helper did not back up previous remaps, so exact pre-preset restoration is not possible automatically. Alternatively, retain the existing uniform swapped layout and select **Use swapped Command and Control** in the new app before enabling mapping.

In either case restore the native screenshot-to-clipboard chord to **Command+Control+Shift+4**; the older setup used Control+Shift+S. Preserve any unrelated custom shortcuts. Do not install the retired helper alongside the new app. New installations need no migration or keyboard agent.

The current package builds only WinMacNav. Migration, shortcut behavior, and resource usage are not native-verified at this revision.
