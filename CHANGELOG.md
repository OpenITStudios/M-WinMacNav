# Changelog

## [Unreleased]
- Cache validated Mac18,5 AppleSMC key metadata in a bounded bitmask; read live values every sample, retry unavailable keys with a one-minute backoff, and preserve sample-scoped connection cleanup.
- Document explicit legacy modifier alignment and safe Dock backup recovery without restoring extra menu controls. Separate reported v0.1.0 evidence from untested Unreleased changes and correct local shell syntax checks.

## [0.1.0] - 2026-12-04
- Build the native window switcher with Swift 6.4 by giving the ranking step an explicit type.
- Read the hottest recognized CPU sensor on Mac mini M6 through a read-only AppleSMC fallback when IOHID has no CPU reading.
- Keep the menu bar usable when keyboard permissions are missing and open the relevant Privacy & Security pane on demand.
- Simplify the menu to a single keyboard mapping action and Quit. Keep the saved modifier layout for existing installs.
- Guard mapped repeats against changed modifiers and repeated browser tab/window actions; report startup failures and prepare a rollback-safe local validation checklist.
- Stabilize indicator color recovery, avoid skipping the first available window when the focused window is omitted, and prune window references on application exit.
- Guard single instance, preserve intentional Quit, pause sampling on sleep and resume eligible mapping on wake.
- Separate bounded RAM and temperature sampling, and escalate RAM colors on public memory pressure notifications.
- Display CPU temperature and estimated available RAM in the existing menu bar item (mapping state in tooltip only) with a native thermometer icon, automatic color hints, one five-second timer and a read-only optional Apple Silicon sensor adapter. Reuse the icon/font and compare rounded numeric values and indicator levels before formatting and updating the title.
- Consolidate into one executable and event tap; retire the automatic keyboard preset helper, its polling and private refresh executable.
- Use native modifier settings and retain the saved uniform swapped layout on upgrades; document one-time removal of the legacy helper.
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
- Verify generated app bundle signing during packaging; document stable path and signing limitations.
- Suppress repeated screenshot keydown; correct browser back/forward and add Ctrl+O.
- Guard native action events against self-routing and avoid starting mappings on orphaned key repeats.
- Remove experimental custom context menu and file creation; preserve native Finder menus and suppress repeated mapped Delete.
