# Changelog

## [Unreleased]
- Guard mapped repeats against changed modifiers and repeated browser tab/window actions; report startup failures and prepare a rollback-safe local validation checklist.
- Stabilize indicator color recovery, avoid skipping the first available window when the focused window is omitted, and prune window references on application exit.
- Guard single instance, preserve intentional Quit, pause sampling on sleep and resume eligible mapping on wake; keep the menu bar visible in desktop guidance.
- Separate bounded RAM and temperature sampling, and escalate RAM colors on public memory pressure notifications.
- Display CPU temperature and estimated available RAM in the existing menu bar item (mapping state in tooltip only) with a native thermometer icon, automatic color hints, one five-second timer and a read-only optional Apple Silicon sensor adapter. Reuse the icon/font and compare rounded numeric values and indicator levels before formatting and updating the title.
- Consolidate into one executable and event tap; retire the automatic keyboard preset helper, its polling and private refresh executable.
- Use native modifier settings with an explicit optional uniform swapped-layout interpretation; document one-time removal of the legacy helper and manual restoration of old settings.
- Enumerate Alt+Tab windows on a single bounded worker; discard obsolete sessions and retain quick-release selection.
- Scope Finder focus queries and messaging timeouts to the foreground Finder process instead of changing the global AX timeout.
- Skip application lookup for ordinary typing and global shortcuts, and share mapped-event translation.
- Recover from eligible event-tap timeouts inside the app; remove the preset agent's 20-second watchdog and forced app restart.
- Rank windows once per entry, reuse switcher rows, and reject queued window actions after a change of foreground process.
- Package an opt-in macOS LaunchAgent to start WinMacNav at login and restart it on process exit.
- Route Finder Delete and Backspace to Trash for recognized file-list focus, including focused rows and cells.
- Allow opting in to keyboard mapping at launch with `--enable`.
- Add native menu-bar application, input routing, screenshot chord, system navigation, window actions and Alt+Tab.
- Add Finder and GUI clipboard mappings, event-driven MRU tracking and disable-time action cancellation.
- Use explicit Finder Ctrl+C then Ctrl+Shift+V for native move; remove inferred cut tracking.
- Add explicit Dock preference preview, backup, apply, conflict-aware restore and diagnostics.
- Verify generated app bundle signing during packaging; document stable path and signing limitations.
- Suppress repeated screenshot keydown; correct browser back/forward and add Ctrl+O.
- Guard native action events against self-routing and avoid starting mappings on orphaned key repeats.
- Remove experimental custom context menu and file creation; preserve native Finder menus and suppress repeated mapped Delete.
- Add native desktop setup checklist and System Settings launcher; preserve existing Dock backup/restore scope.
