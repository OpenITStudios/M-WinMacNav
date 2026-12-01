# Windows-style context menu

Status: experimental source integration for strict Finder candidates. Right-down/up are consumed as a pair; the directory is checked again before showing New. If the check fails, a marked native click is replayed. Unknown contexts pass through. Disable cancels active menu tracking. The resolver requires an empty AXScrollArea and explicit file directory URL; this is not proven to match actual Finder backgrounds. Desktop, alias, inline rename and other approved menu actions remain open. Native validation NOT_EXECUTED.

New item actions now prompt for a name before creation; cancellation creates nothing. This is a naming dialog, not Windows inline rename. Invalid path components are rejected and collisions retain exclusive numbered creation. Desktop and other menu actions remain open.

Open in Terminal uses NSWorkspace to open the resolved directory with Terminal, without shell interpolation. Open Folder uses NSWorkspace. Both remain native-unverified. Desktop classification and other approved actions remain open.
