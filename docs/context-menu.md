# Windows-style context menu

Experimental source integration. New Folder, Text Document and Markdown File use exclusive creation and a cancellable naming dialog. Open Folder and Open in Terminal use NSWorkspace. More Options (macOS) replays a marked native click at the original location, providing access to native Finder actions. Paste is disabled in the custom menu rather than targeting an unverified window. Native options remain available for Paste, Undo, View, Sort and other Finder actions.

The strict Finder resolver requires an empty AXScrollArea and explicit directory URL. This is a candidate, not proven background detection. Desktop detection, alias creation and inline rename are not implemented. Do not claim full Option B acceptance. Native validation NOT_EXECUTED. Unknown contexts pass through. Disable cancels menu tracking and prevents pending naming-dialog creation.
