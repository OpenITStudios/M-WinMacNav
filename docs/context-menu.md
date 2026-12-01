# Windows-style context menu

Status: file creation primitive authored; context interception not enabled.

Approved scope: replace only verified empty Desktop/Finder background clicks. File and folder item menus remain native. Unknown context must pass through. New Folder, Text Document and Markdown File use exclusive creation relative to an opened directory descriptor; no overwrite. Alias creation, rename UI, location resolution, menu presentation and paired mouse event interception remain open. Do not enable interception until the location and background classification are established. Native validation NOT_EXECUTED.
