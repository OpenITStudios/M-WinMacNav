import AppKit
import ApplicationServices

enum FinderNavigation {
    // A local cut intent is valid only for the clipboard produced by our Finder
    // Copy command. We never store paths, file names, or clipboard contents.
    private static var pendingCopy: Int?
    private static var moveCount: Int?

    static func reset() {
        pendingCopy = nil
        moveCount = nil
    }

    private static func fileFocus() -> Bool {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.05)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return false }
        let focus = value as! AXUIElement
        var role: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focus, kAXRoleAttribute as CFString, &role) == .success,
              let name = role as? String,
              ["AXOutline", "AXTable", "AXList", "AXBrowser"].contains(name) else { return false }
        return true
    }

    // Called when Control-X has been translated to the Finder's native Copy.
    static func prepareCut() {
        reset()
        guard fileFocus() else { return }
        pendingCopy = NSPasteboard.general.changeCount
    }

    // Called on a later key event, after Finder had an opportunity to copy.
    private static func validateCopy() {
        guard let before = pendingCopy else { return }
        let board = NSPasteboard.general
        pendingCopy = nil
        if board.changeCount == before + 1, board.types?.contains(.fileURL) == true {
            moveCount = board.changeCount
        } else {
            moveCount = nil
        }
    }

    static func clipboardChanged() {
        // A non-Finder command must not retain a stale cut intent.
        reset()
    }

    static func route(key: Int64, flags: CGEventFlags) -> ShortcutAction? {
        if flags == .maskControl && key == 7 {
            guard fileFocus() else { reset(); return nil }
            prepareCut()
            return ShortcutAction(key: 8, flags: .maskCommand)
        }
        if flags == .maskControl && key == 9 {
            validateCopy()
            let board = NSPasteboard.general
            let canMove = moveCount == board.changeCount &&
                board.types?.contains(.fileURL) == true &&
                fileFocus()
            reset() // One attempt only; Finder remains responsible for the move.
            if canMove {
                return ShortcutAction(key: 9, flags: [.maskAlternate, .maskCommand])
            }
            // Normal copy and unverified clipboard provenance are never moved.
            return ShortcutAction(key: 9, flags: .maskCommand)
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
