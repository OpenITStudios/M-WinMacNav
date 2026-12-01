# Native architecture

Status: source design; implementation pending.

## Decision
Use one first-party Swift/AppKit menu-bar application, Apple frameworks only. No third-party runtime utilities or packages. No Windows-side changes. No custom driver, injection, private API or SIP changes. One event-driven process; no continuous polling.

## Owners
- Input: Quartz CGEventTap, explicit shortcut allowlist, modifier state and fail-open behavior. Device identity is not guaranteed by Quartz; investigate public HID APIs before promising per-device mapping. Preserve terminal, remote and game contexts; IDE focus requires native application keybindings or verified accessibility context.
- Windows: AXUIElement and AXObserver for supported window actions, NSWorkspace for app activation; native screenshot shortcuts. Alt+Tab needs a first-party switcher; thumbnails optional pending Screen Recording permission. Do not claim access to all Spaces or protected windows.
- Finder: native shortcuts, focus-sensitive mapping; cut/move requires verified clipboard semantics, no destructive fallback.
- Mouse: native settings first; public event APIs only for missing behavior.
- Preferences: explicit plan/apply/doctor/restore; preserve unrelated settings and user edits, local backups only. No automatic permissions, updates or installation.
- Right-side original window controls: mandatory unresolved research. No overlay, duplicate controls, global RTL change or injection. Public AppKit APIs do not establish cross-app relocation. Do not claim completion until proven.

## Delivery sequence
1. Adopt pinned AgentSkill and project MainSkill.
2. Native app lifecycle and permissions; keyboard and screenshot mapping.
3. Window switcher and management; Finder/browser/mouse/Dock.
4. Safe settings lifecycle and integrated source review.
5. Deferred native validation on authorized local host.

## Acceptance
Windows physical shortcuts, Win-alone search, Win+Shift+S to clipboard and Ctrl+V paste; native terminal behavior; window switching and snapping; Finder navigation; reversible settings. Unsupported operations must fail open. No input or clipboard logging. No third-party dependencies. Native proof NOT_EXECUTED.
