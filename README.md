# M-WinMacNav

First-party Windows-like daily navigation for macOS using Swift and public Apple frameworks. No third-party runtime utilities or packages. Native titlebar controls remain unchanged.

## Source development
See [architecture](docs/architecture.md), [input](docs/input-foundation.md), [system navigation](docs/system-navigation.md), [window actions](docs/window-engine.md), [switcher](docs/window-switcher.md), [Finder](docs/finder-clipboard.md) and [settings](docs/settings.md).

Packaging source: `bash scripts/package-app.sh` on an authorized macOS local host, producing `.build/WinMacNav.app` with stable bundle identifier `com.openitstudios.winmacnav`. Optional `WINMACNAV_SIGN_IDENTITY` allows consistent Developer ID signing; an ad-hoc signature does not guarantee Accessibility/Input Monitoring permission persistence. Keep the app at one stable path and do not assume repeated ad-hoc rebuilding preserves macOS permissions.

The Apple silicon build was packaged, installed and started on macOS 27.2.1. The installed app's keyboard event tap was confirmed active. That evidence applies to the earlier installed build, not the current source. Live end-to-end coverage of individual shortcuts remains incomplete. Alt+Tab now collects windows off the main run loop with a soft time budget; slow or excess windows may be omitted.

Daily scope: native mouse, common GUI editing, Win+Shift+S to clipboard, basic window/Finder/browser navigation. Finder file move: Ctrl+C then Ctrl+Shift+V. Original mapped key events are replaced, not duplicated; unmapped shortcuts remain native. The app itself leaves shortcut preferences to macOS.

Finder uses native context menus. Delete and Backspace map to Move to Trash, F2 to Rename, and Enter to Open in recognized file-list focus. Ctrl+Shift+N creates a folder using Finder's native shortcut. Unknown focus passes through.

When macOS has swapped Command and Control, WinMacNav uses the remapped Windows modifier for Spotlight and leaves the screenshot chord to macOS. In **System Settings → Keyboard → Keyboard Shortcuts → Screenshots**, set **Copy picture of selected area to the clipboard** to **Control+Shift+S** for that keyboard layout. When WinMacNav is closed, start it with mapping enabled for the session using `open -a WinMacNav --args --enable`. Alternatively, select **Enable keyboard mapping** from the WinMacNav menu. Both paths require Accessibility and Input Monitoring.

Windows-like Desktop Setup provides native settings guidance for menu bar auto-hide, Stage Manager and Hot Corners. Existing Dock backup/restore covers only the six app-managed Dock keys; manual settings must be restored manually.

## Keep WinMacNav running

The optional [LaunchAgent](packaging/com.openitstudios.winmacnav.autostart.plist) starts WinMacNav at login and relaunches it if the process exits. It uses macOS launchd and runs the same WinMacNav executable with `--enable`. Install the app in `/Applications/WinMacNav.app`, grant Accessibility and Input Monitoring, and quit any manually started WinMacNav instance before loading the agent.

```sh
label=com.openitstudios.winmacnav.autostart
mkdir -p "$HOME/Library/LaunchAgents"
install -m 644 "packaging/$label.plist" "$HOME/Library/LaunchAgents/$label.plist"
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/$label.plist"
```

To disable automatic launching, unload it with `launchctl bootout "gui/$(id -u)/com.openitstudios.winmacnav.autostart"` and move its plist out of `~/Library/LaunchAgents`. The agent was verified on macOS 27.2.1 by stopping WinMacNav and observing it restart with its keyboard event tap active.

### Use the same keyboard preset on every device

The optional keyboard-preset agent applies the same Win/Command ↔ Control swap to both sides of every connected keyboard, including built-in keyboards. macOS stores these settings per device. The agent applies one shared preset to new devices at login and on connection, with a two-minute fallback scan. Enabling this policy replaces existing modifier remaps for connected keyboards. The agent does not read keystrokes.

Set **Copy picture of selected area to the clipboard** to **Control+Shift+S** in macOS as described above. Keep the WinMacNav autostart agent enabled. Then install the keyboard-preset agent from the checkout:

```sh
bash scripts/install-keyboard-preset.sh
```

The main app now owns event-tap recovery. It makes one recovery attempt per 30-second cooldown after a timeout only when no mapped key sequence is active and permissions remain available. Explicit disable and other failures stay off until manually enabled (within the running app). The preset agent no longer checks or restarts the main app. The existing launchd job still launches with `--enable` after process exit or login.

The preset helper is retained for compatibility with saved per-device settings. Its existing private `activateSettings` executable is a known exception to the public-API target, not a supported public API. Apple’s public HID remapping is temporary and can overlap saved modifier settings; migration is held until an equivalent reversible approach is established. Do not layer a new HID remap over the saved preset.

```sh
bash scripts/install-keyboard-preset.sh --uninstall
```

Uninstalling stops the preset policy and fallback scan. To undo the saved modifier swaps, use **Restore Defaults** in **System Settings → Keyboard → Keyboard Shortcuts → Modifier Keys** for the affected keyboards.
