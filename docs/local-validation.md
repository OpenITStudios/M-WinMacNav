# Local validation — WinMacNav

Status: SOURCE_READY_FOR_LOCAL; native validation NOT_EXECUTED in ChatGPT/GitHub. This checklist is not a release, a test result or authorization to overwrite an installed build. Use a user-authorized local agent on the actual Mac. Record the exact tested Git commit, macOS version, architecture, Swift version, app path and signing identity. Do not substitute CI or a cloud host.

## 1. Build without changing the installed app

Use the selected main revision in a clean checkout (or a separate worktree if the existing checkout has changes). Confirm the requested revision rather than blindly using the latest remote commit.

```sh
git status --short
git rev-parse HEAD
sw_vers
uname -m
swift --version
bash -n scripts/package-app.sh scripts/remove-legacy-keyboard-preset.sh
plutil -lint packaging/Info.plist packaging/com.openitstudios.winmacnav.autostart.plist
swift test
bash scripts/package-app.sh
```

The package script builds only WinMacNav, checks the copied binary before signing and verifies the app signature. The output is `.build/WinMacNav.app`. Stop on any build/test/signing failure; do not replace the installed app or lower assertions. Use a stable test path and signing identity. Ad-hoc rebuilds may require permission renewal.

## 2. Isolated trial

- Record whether the existing main and keyboard-preset LaunchAgents are loaded using `launchctl print gui/$(id -u)/com.openitstudios.winmacnav.autostart` and the corresponding `com.openitstudios.winmacnav.keyboard-preset` label. With user authorization, unload loaded jobs for the trial (bootout the exact job, not the GUI domain). Do not remove their files yet. Quit the previous app and confirm no WinMacNav or apply-keyboard-preset process remains.
- Launch the built app explicitly: `open -n "$PWD/.build/WinMacNav.app"`. Do not launch by bundle name when both copies exist. Grant Accessibility and Input Monitoring only to the intended test app as needed. Monitoring is available before enabling keyboard mapping.
- Keep existing modifier settings unchanged for the trial. Enable mapping explicitly. New installations use the default modifier layout, and upgrades keep a previously saved uniform swapped layout. Use native Command+Control+Shift+4 as the screenshot-to-clipboard binding; record the prior binding before changing it. Do not reset unrelated modifier or Dock preferences. Mixed layouts are unsupported.
- If a duplicate launch is attempted while the test app is running, only one new-version instance should remain. Confirm that Quit really exits when the test app is not under an old KeepAlive job.

## 3. Acceptance checklist

| ID | Scenario | Expected result |
| --- | --- | --- |
| QI-01 | Launch / idle / light and dark menu bars | Thermometer, whole °C or N/A, RAM with one decimal GB, no ON/OFF text; legible colors. No dashboard. |
| QI-02 | Normal workload changes and 5-second sampling | Rounded values update when changed; stable values do not rebuild the title. Compare available RAM as an estimate, not exact Activity Monitor pressure. Compare CPU readings to recognized CPU sensors in Hot if available; stop if Celsius is unsupported on the target. |
| QI-03 | Sleep/wake and sensor failure | No stale pre-sleep sample; fresh RAM independently of temperature; unavailable readings show N/A. Do not force high temperatures or exhaust RAM to test colors; use the authored boundary/hysteresis tests. |
| IN-01 | Default/swapped layout | Win-alone, Win+E/D/S/L/Tab, Win+Shift+S to clipboard, Ctrl+C/V/Z and Ctrl+Shift+Esc match documented behavior. Lock test only when user is ready to unlock. |
| IN-02 | Repeat / disable / permission loss | Release modifiers before the held key; old mapped repeats stop. Hold one-shot keys on disposable data; no repeated file move/delete or tab close. Disable while a mapped key is held; no stuck modifiers or queued actions. Permission loss fails open; explicitly re-enable when restored. |
| IN-03 | Finder disposable files | Copy, explicit move, create folder, open, rename and Trash on test files only; editing a filename/search field must not Trash a file. No custom menu; native context menu remains. |
| IN-04 | Browser, TextEdit, Terminal, IDE and remote app | Supported editing/navigation works; unrelated input passes through. Explicit global system chords may override native bindings; record conflicts rather than assuming universal compatibility. |
| WIN-01 | Alt+Tab forward/reverse, rapid release, Escape, mouse-down, focus change | Correct current selection, cancellation, no delayed switch after cancellation. Test multiple windows, minimized windows and Spaces; slow/protected windows may be omitted. |
| WIN-02 | Win+arrows, restore and Alt+F4 | Use disposable windows, including two windows in one app. Focus change must not close another window. Verify multi-display geometry and restoration. |
| LIFE-01 | Sleep/wake with mapping enabled and disabled | Only previously enabled mapping resumes with permission. Monitoring resumes. |
| LIFE-02 | Installed LaunchAgent (separate approved trial) | Login/start, one process, recovery on unsuccessful exit, normal Quit stays closed. Verify old keyboard helper is absent. Do not claim success from a manually launched app alone. |
| RES-01 | Idle and ordinary workload | One application process, no helper/subprocess from monitoring. Capture CPU, memory footprint/RSS, energy impact and wakeups over a sustained idle interval, then compare after typical input, Alt+Tab and sleep/wake. No sustained growth or noticeable input delay; compare with previous build under equivalent conditions. |

## 4. Evidence and rollback

Record PASS/FAIL/NOT_EXECUTED per scenario with exact commit and actual observed result. Save screenshots only if they contain no private data. Record peak/typical measurements, not a single instantaneous CPU sample; do not claim zero overhead. Existing limitations: undocumented Apple Silicon sensor ABI/name compatibility, synchronous live AX operations, bounded window enumeration, global shortcut conflicts and best-effort paired release when permissions disappear.

After the isolated trial, quit the test app. Restore recorded screenshot/modifier choices if changed; reload only the previous jobs that were originally loaded if returning to the previous build. Do not run the legacy removal script until the user chooses migration. The old helper did not save prior modifier mappings. Before an approved installed upgrade, keep a separate backup of the old app and job plist, unload the old jobs, follow the README migration, retain the stable installation path/signing identity, and install the updated LaunchAgent policy. If the upgrade fails, restore the prior bundle and plist and reload the original jobs as appropriate. Keep existing Dock backup and user files untouched. No release or version bump is implied by a successful trial.
