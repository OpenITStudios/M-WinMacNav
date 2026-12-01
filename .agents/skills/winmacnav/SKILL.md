---
name: winmacnav
description: Develop and review first-party Windows-like daily navigation for macOS.
---

Read docs/architecture.md and the local project profile. Use public Apple APIs only. Preserve native titlebar controls. Keep one event-driven Swift application, no third-party dependencies, no input logging. Preserve terminal and IDE contexts; fail open when context is unknown. Review shortcut conflicts, permissions, affected consumers and reversible settings. Native validation is deferred under the project profile.
