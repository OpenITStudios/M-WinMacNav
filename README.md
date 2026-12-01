# M-WinMacNav

First-party Windows-like daily navigation for macOS using Swift and public Apple frameworks. No third-party runtime utilities or packages. Native titlebar controls remain unchanged.

## Source development
See [architecture](docs/architecture.md), [input](docs/input-foundation.md), [system navigation](docs/system-navigation.md), [window actions](docs/window-engine.md), [switcher](docs/window-switcher.md), [Finder](docs/finder-clipboard.md) and [settings](docs/settings.md).

Packaging source: `bash scripts/package-app.sh` on an authorized macOS local host, producing `.build/WinMacNav.app` with stable bundle identifier `com.openitstudios.winmacnav`. Optional `WINMACNAV_SIGN_IDENTITY` allows consistent Developer ID signing; an ad-hoc signature does not guarantee Accessibility/Input Monitoring permission persistence. Keep the app at one stable path and do not assume repeated ad-hoc rebuilding preserves macOS permissions.

No build, installation or native test has been executed in this source-only session. Full compatibility remains incomplete.

Daily scope: native mouse, common GUI editing, Win+Shift+S to clipboard, basic window/Finder/browser navigation. Finder file move: Ctrl+C then Ctrl+Shift+V. Original mapped key events are replaced, not duplicated; unmapped shortcuts remain native. No permanent shortcut settings changes.

Finder uses native context menus. Delete maps to Move to Trash, F2 to Rename, Enter to Open in recognized file-list focus; Ctrl+Shift+N creates a folder using Finder's native shortcut. Unknown focus passes through.

Windows-like Desktop Setup provides native settings guidance for menu bar auto-hide, Stage Manager and Hot Corners. Existing Dock backup/restore covers only the six app-managed Dock keys; manual settings must be restored manually.
