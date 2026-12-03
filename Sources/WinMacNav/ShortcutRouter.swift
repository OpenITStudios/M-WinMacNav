import ApplicationServices

struct ShortcutAction {
    let key: Int64
    let flags: CGEventFlags
    var repeats: Bool = true
}

enum ShortcutRouter {
    static let editing: Set<Int64> = [0, 6, 7, 8, 9, 1, 3, 35, 31]
    static let browsers: Set<String> = ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox"]
    static let gui: Set<String> = ["com.apple.finder", "com.apple.mail", "com.apple.iWork.Pages", "com.apple.iWork.Numbers", "com.apple.iWork.Keynote", "com.microsoft.Word", "com.microsoft.Excel", "com.microsoft.Powerpoint", "com.hnc.Discord", "net.whatsapp.WhatsApp", "com.tinyspeck.slackmacgap"]
    private static func action(_ key: Int64, _ flags: CGEventFlags) -> ShortcutAction {
        ShortcutAction(key: key, flags: flags)
    }
    // Interpret incoming shortcut modifiers only. Output flags are always native
    // macOS flags; unmapped events retain their original flags.
    static func logicalFlags(_ flags: CGEventFlags, swapped: Bool) -> CGEventFlags {
        guard swapped else { return flags }
        var result = flags.subtracting([.maskCommand, .maskControl])
        if flags.contains(.maskCommand) { result.insert(.maskControl) }
        if flags.contains(.maskControl) { result.insert(.maskCommand) }
        return result
    }
    // A held key cannot keep executing its old shortcut after modifiers change.
    static func permitsRepeat(repeatable: Bool, original: CGEventFlags, current: CGEventFlags) -> Bool {
        repeatable && original == current
    }
    // System chords do not require an application lookup.
    static func globalRoute(key: Int64, flags: CGEventFlags) -> ShortcutAction? {
        if flags == [.maskCommand, .maskShift] && key == 1 {
            return ShortcutAction(key: 21, flags: [.maskCommand, .maskControl, .maskShift], repeats: false)
        }
        if flags == .maskCommand && key == 1 { return ShortcutAction(key: 49, flags: .maskCommand, repeats: false) }
        if flags == .maskCommand && key == 37 { return ShortcutAction(key: 12, flags: [.maskCommand, .maskControl], repeats: false) }
        if flags == .maskCommand && key == 48 { return ShortcutAction(key: 126, flags: .maskControl, repeats: false) }
        return nil
    }
    // Conservative fast path: plain typing and unrelated chords need no app lookup.
    static func requiresContext(key: Int64, flags: CGEventFlags) -> Bool {
        if flags == .maskControl {
            return editing.contains(key) || [16, 37, 115, 119, 123, 124, 51, 117, 17, 13, 45, 15, 24, 27, 29].contains(key)
        }
        if flags == [.maskControl, .maskShift] { return [1, 9, 17, 45, 115, 119, 123, 124].contains(key) }
        if flags == .maskAlternate { return [123, 124, 126].contains(key) }
        if flags.isEmpty { return [36, 51, 96, 115, 117, 119, 120].contains(key) }
        return flags == .maskShift && [115, 119].contains(key)
    }
    static func route(key: Int64, flags: CGEventFlags, bundle: String?) -> ShortcutAction? {
        guard let bundle, browsers.contains(bundle) || gui.contains(bundle) || bundle == "com.apple.TextEdit" else { return nil }
        if bundle == "com.apple.finder" {
            if flags == .maskControl && key == 7 { return nil }
            if flags == .maskControl && key == 37 { return action(5, [.maskCommand, .maskShift]) }
            if flags == [.maskControl, .maskShift] && key == 45 { return ShortcutAction(key: 45, flags: [.maskCommand, .maskShift], repeats: false) }
            if flags == .maskAlternate && key == 126 { return action(126, .maskCommand) }
            if flags == .maskAlternate && (key == 123 || key == 124) { return action(key == 123 ? 33 : 30, .maskCommand) }
        }
        if flags == .maskControl && editing.contains(key) { return action(key, .maskCommand) }
        if flags == .maskControl && key == 16 { return action(6, [.maskCommand, .maskShift]) }
        if flags == [.maskControl, .maskShift] && key == 1 { return action(key, [.maskCommand, .maskShift]) }
        if bundle == "com.apple.TextEdit" {
            let shift = flags.contains(.maskShift)
            let base = flags.subtracting(.maskShift)
            let selection: CGEventFlags = shift ? .maskShift : []
            if base == [] && (key == 115 || key == 119) {
                return action(key == 115 ? 123 : 124, selection.union(.maskCommand))
            }
            if base == .maskControl {
                if key == 115 || key == 119 { return action(key == 115 ? 126 : 125, selection.union(.maskCommand)) }
                if key == 123 || key == 124 { return action(key, selection.union(.maskAlternate)) }
                if !shift && (key == 51 || key == 117) { return action(key, .maskAlternate) }
            }
        }
        if browsers.contains(bundle) {
            if flags == .maskControl && [17, 13, 45, 37, 15, 24, 27, 29].contains(key) {
                // Opening/closing tabs or windows and reload are one-shot.
                return ShortcutAction(key: key, flags: .maskCommand, repeats: ![17, 13, 45, 15].contains(key))
            }
            if flags == [.maskControl, .maskShift] && key == 17 {
                return ShortcutAction(key: key, flags: [.maskCommand, .maskShift], repeats: false)
            }
            if flags == [] && key == 96 { return ShortcutAction(key: 15, flags: .maskCommand, repeats: false) }
            if flags == .maskAlternate && (key == 123 || key == 124) { return action(key == 123 ? 33 : 30, .maskCommand) }
        }
        return nil
    }
}
