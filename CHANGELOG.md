# Changelog

## [Unreleased]
- Add native menu-bar application, input routing, screenshot chord, system navigation, window actions and Alt+Tab.
- Add Finder and GUI clipboard mappings, event-driven MRU tracking and disable-time action cancellation.
- Use explicit Finder Ctrl+C then Ctrl+Shift+V for native move; remove inferred cut tracking.
- Add explicit Dock preference preview, backup, apply, conflict-aware restore and diagnostics.
- Verify generated app bundle signing during packaging; document stable path and signing limitations.
- Suppress repeated screenshot keydown; correct browser back/forward and add Ctrl+O.
- Guard native action events against self-routing and avoid starting mappings on orphaned key repeats.
- Integrate experimental Finder New submenu with paired right-click interception and native fallback.
- Add cancellable naming dialog for context-menu New items and reject invalid path components.
- Add context menu Open in Terminal and Open Folder actions using NSWorkspace.
- Add native More Options fallback and cancellation guard for pending New item dialogs.
