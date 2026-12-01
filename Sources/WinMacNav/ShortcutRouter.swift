import ApplicationServices

struct ShortcutAction {
    let key: Int64
    let flags: CGEventFlags
}

enum ShortcutRouter {
    static let editing: Set<Int64> = [0, 6, 7, 8, 9, 1, 3, 35]
    static let browsers: Set<String> = ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox"]
    static let gui: Set<String> = ["com.apple.finder", "com.apple.mail", "com.apple.iWork.Pages", "com.apple.iWork.Numbers", "com.apple.iWork.Keynote", "com.microsoft.Word", "com.microsoft.Excel", "com.microsoft.Powerpoint", "com.hnc.Discord", "net.whatsapp.WhatsApp", "com.tinyspeck.slackmacgap"]
    static func route(key: Int64, flags: CGEventFlags, bundle: String?) -> ShortcutAction? {
        func action(_ key: Int64, _ flags: CGEventFlags) -> ShortcutAction {
            ShortcutAction(key: key, flags: flags)
        }
        // System screenshot chord intentionally works outside the GUI allowlist.
        if flags == [.maskCommand, .maskShift] && key == 1 {
            return action(21, [.maskCommand, .maskControl, .maskShift])
        }
        if flags == .maskCommand && key == 1 { return action(49, .maskCommand) }
        if flags == .maskCommand && key == 37 { return action(12, [.maskCommand, .maskControl]) }
        if flags == .maskCommand && key == 48 { return action(126, .maskControl) }
        guard let bundle, browsers.contains(bundle) || gui.contains(bundle) || bundle == "com.apple.TextEdit" else { return nil }
        if bundle == "com.apple.finder" {
            if flags == .maskControl && key == 7 { return nil } // File cut requires a separate verified transaction.
            if flags == .maskControl && key == 37 { return action(5, [.maskCommand, .maskShift]) }
            if flags == [.maskControl, .maskShift] && key == 45 { return action(45, [.maskCommand, .maskShift]) }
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
                return action(key, .maskCommand)
            }
            if flags == [.maskControl, .maskShift] && key == 17 { return action(key, [.maskCommand, .maskShift]) }
            if flags == [] && key == 96 { return action(15, .maskCommand) }
            if flags == .maskAlternate && (key == 123 || key == 124) { return action(key, .maskCommand) }
        }
        return nil
    }
}
