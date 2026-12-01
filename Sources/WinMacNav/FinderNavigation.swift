import AppKit
import ApplicationServices

enum FinderNavigation {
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
        var pid: pid_t = 0
        guard AXUIElementGetPid(focus, &pid) == .success,
              NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.finder" else { return false }
        return true
    }

    static func route(key: Int64, flags: CGEventFlags) -> ShortcutAction? {
        if flags == [.maskControl, .maskShift] && key == 9 {
            guard fileFocus() else { return nil }
            return ShortcutAction(key: 9, flags: [.maskAlternate, .maskCommand])
        }
        guard flags.isEmpty, [36, 120, 117].contains(key), fileFocus() else { return nil }
        switch key {
        case 36: return ShortcutAction(key: 31, flags: .maskCommand)
        case 120: return ShortcutAction(key: 36, flags: [])
        case 117: return ShortcutAction(key: 51, flags: .maskCommand)
        default: return nil
        }
    }
}
