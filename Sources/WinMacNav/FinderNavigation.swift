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
        var pid: pid_t = 0
        guard AXUIElementGetPid(focus, &pid) == .success,
              NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.finder" else { return false }
        var element = focus
        for _ in 0..<4 {
            var role: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success,
                  let name = role as? String else { return false }
            if ["AXOutline", "AXTable", "AXList", "AXBrowser"].contains(name) { return true }
            guard ["AXRow", "AXCell", "AXImage", "AXStaticText"].contains(name) else { return false }
            var parent: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parent) == .success,
                  let parent, CFGetTypeID(parent) == AXUIElementGetTypeID() else { return false }
            element = parent as! AXUIElement
        }
        return false
    }

    static func route(key: Int64, flags: CGEventFlags) -> ShortcutAction? {
        if flags == [.maskControl, .maskShift] && key == 9 {
            guard fileFocus() else { return nil }
            return ShortcutAction(key: 9, flags: [.maskAlternate, .maskCommand])
        }
        guard flags.isEmpty, [36, 120, 117, 51].contains(key), fileFocus() else { return nil }
        switch key {
        case 36: return ShortcutAction(key: 31, flags: .maskCommand)
        case 120: return ShortcutAction(key: 36, flags: [])
        case 117, 51: return ShortcutAction(key: 51, flags: .maskCommand)
        default: return nil
        }
    }
}
