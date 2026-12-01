# Input foundation
Opt-in Quartz event tap replaces mapped keydown and keyup events, or consumes events handled by app actions. Unmapped events pass through. Win+Shift+S maps to Command+Control+Shift+4 (selection to clipboard); repeated keydown is suppressed. Ctrl+C/V and common editing shortcuts map to Command in supported GUI apps. No permanent native shortcut settings changes, custom mouse engine or clipboard history. Native build and behavior NOT_EXECUTED.

Synthetic Spotlight and Show Desktop events carry a process-defined marker and bypass the mapper. This prevents self-routing, not conflicts with third-party tools or customized native shortcuts. Native screenshot bindings must remain enabled for the mapped action to work.
