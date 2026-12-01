# M-WinMacNav

First-party Windows-like daily navigation for macOS using Swift and public Apple frameworks. No third-party runtime utilities or packages. Native titlebar controls remain unchanged.

## Source development
See [architecture](docs/architecture.md), [input](docs/input-foundation.md), [system navigation](docs/system-navigation.md), [window actions](docs/window-engine.md), [switcher](docs/window-switcher.md), [Finder](docs/finder-clipboard.md) and [settings](docs/settings.md).

Packaging source: `bash scripts/package-app.sh` on an authorized macOS local host, producing `.build/WinMacNav.app`. Stable bundle identifier `com.openitstudios.winmacnav`; optional `WINMACNAV_SIGN_IDENTITY` for consistent signing. Ad-hoc signing does not guarantee permission persistence across builds. No build, installation or native test has been executed. Full compatibility remains incomplete.
