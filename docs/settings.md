# Settings

WinMacNav's menu contains keyboard mapping and Quit. Enabling mapping from the menu opens the first missing permission in macOS System Settings. Startup and wake leave mapping off quietly when a required permission is missing. Ctrl+Shift+Esc opens Activity Monitor when mapping is enabled.

Manage mouse, modifier keys, desktop and Dock settings in macOS System Settings. To keep Quick Information visible, configure macOS to always show the menu bar. Existing Dock backups remain at `~/Library/Application Support/WinMacNav/dock-backup.plist`.

## Legacy modifier layout

New installations interpret the default macOS modifier layout. Earlier versions could save `swappedModifiers`; that value is still honored. Do not change it automatically or assume the physical keyboard layout.

When switching a previously configured installation back to the default layout (or intentionally retaining the uniform swap), first record the original macOS modifier and screenshot settings. Unload any active old LaunchAgent using the README procedure and quit WinMacNav. Inspect the app-owned preference as the logged-in user (no sudo):

```sh
defaults read com.openitstudios.winmacnav swappedModifiers
```

An absent key means the default layout. After manually setting every keyboard to the intended layout in System Settings, use **only one** of the following commands:

- Default macOS layout: `defaults write com.openitstudios.winmacnav swappedModifiers -bool false`
- Existing uniform Command/Control swap: `defaults write com.openitstudios.winmacnav swappedModifiers -bool true`

Reopen the intended app, enable mapping and verify Win-alone, Ctrl+C/V and screenshot-to-clipboard. Restore the previously recorded app preference (or delete just this key if it was absent) and macOS settings if rolling back. These commands change only the app's interpretation, not the OS modifier keys. Mixed layouts remain unsupported. The procedure is documented, not executed on a device.

## Legacy Dock backup

Do not delete or overwrite a previous Dock backup just because the menu no longer offers Restore. If restoration is needed, keep a copy of the backup and use the previous installed version that created it, or the reviewed pre-release [restore implementation](https://github.com/OpenITStudios/M-WinMacNav/blob/e68bf97c7c4032117148611e928ed1fa8997eeb9/Sources/WinMacNav/DockPreferences.swift) with its original app. Stop the current app and unload its LaunchAgent before using the old build; use a user-authorized local trial and preserve conflicting user edits. Reopen the current app afterwards. Do not reinstall the retired keyboard preset or overwrite unrelated Dock preferences.
