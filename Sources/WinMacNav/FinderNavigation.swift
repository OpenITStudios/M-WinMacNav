import AppKit
import ApplicationServices

enum FinderNavigation {
    private static var pendingCopy: Int?
    private static var moveCount: Int?
    static func reset() { pendingCopy = nil; moveCount = nil }
    private static func fileFocus() -> Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.05)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return false }
        let focus = value as! AXUIElement
        var role: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focus, kAXRoleAttribute as CFString, &role) == .success,
              let name = role as? String, ["AXOutline", "AXTable", "AXList", "AXBrowser"].contains(name) else { return false }
        return true
    }
    static func route(key: Int64, flags: CGEventFlags) -> ShortcutAction? {
        if flags == .maskControl && key == 7 {
            reset()
            guard fileFocus() else { return nil }
            pendingCopy = NSPasteboard.general.changeCount
            return ShortcutAction(key: 8, flags: .maskCommand)
        }
        if flags == .maskControl && key == 9 {
            let board = NSPasteboard.general
            if let before = pendingCopy {
                pendingCopy = nil
                if board.changeCount == before + 1 && board.types?.contains(.fileURL) == true {
                    moveCount = board.changeCount
                }
            }
            let valid = moveCount == board.changeCount && board.types?.contains(.fileURL) == true
            reset()
            if valid && fileFocus() { return ShortcutAction(key: 9, flags: .maskCommand) } // Safe copy fallback until provenance is verified.
            return nil
        }
        if flags == .maskControl && key == 8 { reset() }
        guard flags.isEmpty, [36, 120, 117].contains(key), fileFocus() else { return nil }
        switch key {
        case 36: return ShortcutAction(key: 31, flags: .maskCommand)
        case 120: return ShortcutAction(key: 36, flags: [])
        case 117: return ShortcutAction(key: 51, flags: .maskCommand)
        default: return nil
        }
    }
}
