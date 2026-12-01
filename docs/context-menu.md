# Windows-style context menu

Status: experimental source integration for strict Finder candidates. Right-down/up are consumed as a pair; the directory is checked again before showing New. If the check fails, a marked native click is replayed. Unknown contexts pass through. Disable cancels active menu tracking. The resolver requires an empty AXScrollArea and explicit file directory URL; this is not proven to match actual Finder backgrounds. Desktop, alias, inline rename and other approved menu actions remain open. Native validation NOT_EXECUTED.
