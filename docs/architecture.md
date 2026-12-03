# Native architecture

Status: daily-use source integration; native validation deferred.

## Decision
Use one first-party Swift/AppKit menu-bar application, Apple frameworks only. No third-party runtime utilities or packages. No Windows-side changes. No custom driver, injection, private API or SIP changes. One event-driven main process is the target. The existing opt-in keyboard preset helper remains a compatibility exception: it uses saved modifier preferences, an undocumented refresh executable and a two-minute fallback scan. No new private API use is introduced. Consolidation is held because public temporary HID remapping does not preserve the existing saved per-device contract and may double-remap keys. The helper no longer supervises or restarts the main app.

## Owners
- Input: Quartz CGEventTap, explicit shortcut allowlist, modifier state and fail-open behavior. Device identity is not guaranteed by Quartz; per-device mapping is out of scope. Preserve terminal, remote and game contexts; IDE focus requires native application keybindings or verified accessibility context.
- Windows: AXUIElement and AXObserver for supported window actions, NSWorkspace for app activation; native screenshot shortcuts. Alt+Tab needs a first-party switcher; thumbnails optional pending Screen Recording permission. Do not claim access to all Spaces or protected windows.
- Finder: native shortcuts, focus-sensitive mapping; explicit native move; no inferred clipboard intent. Native context menus only; no custom file creation or mouse interception.
- Mouse: native settings only.
- Preferences: explicit plan/apply/doctor/restore; preserve unrelated settings and user edits, local backups only. No automatic permissions, updates or installation.
- Native titlebar controls remain unchanged. Relocation, overlays and RTL modifications are explicitly out of scope.

## Delivery sequence
1. Adopt pinned AgentSkill and project MainSkill.
2. Native app lifecycle and permissions; keyboard and screenshot mapping.
3. Window switcher and management; Finder/browser/mouse/Dock.
4. Safe settings lifecycle and integrated source review.
5. Deferred native validation on authorized local host.

## Acceptance
Windows physical shortcuts, Win-alone search, Win+Shift+S to clipboard and Ctrl+V paste; native terminal behavior; window switching and snapping; Finder navigation; reversible settings. Unsupported operations must fail open. No input or clipboard logging. No third-party dependencies. Native proof NOT_EXECUTED.
