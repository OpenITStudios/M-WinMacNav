# Native architecture

Status: v0.1.0 source release published; later source changes are Unreleased. Reported tagged-release validation and remaining native acceptance are recorded in [local validation](local-validation.md).

## Decision
Use one first-party Swift/AppKit menu-bar application, Apple frameworks only. No third-party runtime utilities or packages. No Windows-side changes. No custom driver, injection or SIP changes. Public Apple APIs only except the approved read-only CPU temperature adapter (optional undocumented IOHID symbols and a Mac mini M6 AppleSMC fallback limited to CPU temperature keys). One event-driven application and one executable target; no keyboard helper, HID remapping, keyboard polling or private refresh executable. Quick Information alone uses a five-second timer with one-second tolerance for live metrics, separate bounded utility work items for RAM and temperature, and no history. Public memory pressure events can escalate the RAM color. Sampling pauses on sleep and resumes on wake. The native thermometer symbol and font are reused. Rounded numeric values (whole degrees Celsius and one decimal GB) and indicator levels are compared before formatting. Title updates occur only when rounded values, levels or availability change; the five-second sampling interval remains unchanged. Native modifier settings remain user-owned. Default layout is recommended; upgrades retain the previously saved uniform Command/Control swap without writing system preferences. Explicit legacy migration is documented in settings.md. Mixed device layouts are unsupported. See README for one-time legacy helper removal and manual preference restoration.

## Owners
- Input: Quartz CGEventTap, explicit shortcut allowlist, modifier state and fail-open behavior. Device identity is not guaranteed by Quartz; per-device mapping is out of scope. Preserve terminal, remote and game contexts; IDE focus requires native application keybindings or verified accessibility context.
- Windows: AXUIElement and AXObserver for supported window actions, NSWorkspace for app activation; native screenshot shortcuts. Alt+Tab needs a first-party switcher; thumbnails optional pending Screen Recording permission. Do not claim access to all Spaces or protected windows.
- Finder: native shortcuts, focus-sensitive mapping; explicit native move; no inferred clipboard intent. Native context menus only; no custom file creation or mouse interception.
- Quick Information: existing status item, hottest recognized Apple Silicon CPU sensor or N/A, public thermal state, estimated available RAM, fixed color hints. The statically linked C adapter dynamically resolves IOHID read symbols and caches CPU services; failed IOHID discovery is retried at most once per minute. If no IOHID reading is available on Mac18,5, the adapter submits only key-info and read-bytes requests for a fixed AppleSMC CPU sensor list. A bounded bitmask caches validated float metadata; missing or invalidated keys are probed at most once per minute. Connections remain sample-scoped, and live temperature values are never cached across samples. No hardware writes, added privileges, settings, subprocess or third-party runtime.
- Mouse: native settings only.
- Menu: keyboard mapping and Quit. macOS owns desktop settings and permissions. Existing Dock backup files remain on disk.
- Native titlebar controls remain unchanged. Relocation, overlays and RTL modifications are explicitly out of scope.

## Delivery sequence
1. Adopt pinned AgentSkill and project MainSkill.
2. Native app lifecycle and permissions; keyboard and screenshot mapping.
3. Window switcher and management; Finder/browser/mouse/Dock.
4. Safe settings lifecycle and integrated source review.
5. Tagged release reported partial local validation; remaining acceptance and Unreleased verification stay with the authorized local host.

## Acceptance
Windows physical shortcuts, Win-alone search, Win+Shift+S to clipboard and Ctrl+V paste; native terminal behavior; window switching and snapping; Finder navigation; reversible settings. Unsupported operations must fail open. No input or clipboard logging. No third-party dependencies. Native verification of Unreleased changes NOT_EXECUTED; see local validation for the reported v0.1.0 baseline.
