# Finder and clipboard

Within Finder's recognized file-list focus, Ctrl+X is translated to Finder's native Command+C and records only a local clipboard change-count boundary. On Ctrl+V, the app confirms that exactly one clipboard change occurred, that the current pasteboard advertises file URLs, and that Finder's file list is focused. Only then is the keystroke translated to Finder's native **Option+Command+V (Move Item Here)**. Otherwise Ctrl+V uses native Command+V (copy/paste). No paths, names, or clipboard contents are stored; WinMacNav never deletes or moves files directly.

This is a conservative, one-shot intent tracker, not a cryptographic provenance guarantee: another process could replace the clipboard with file URLs at the same change-count boundary. In that case it could request Finder's native move. The mapping deliberately does not promise absolute provenance, and Finder remains responsible for permissions, conflict dialogs and the actual operation. The cut intent is cleared on other clipboard editing actions, app changes and engine disable. File-list focus support varies by Finder view and Accessibility exposure.

Native execution and clipboard-race validation: **NOT_EXECUTED**.
