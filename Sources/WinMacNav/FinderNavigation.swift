import AppKit
import ApplicationServices

enum FinderNavigation {
    private static func fileFocus() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == "com.apple.finder" else { return false }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(owner, 0.02)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(owner, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return false }
        let focus = value as! AXUIElement
        var pid: pid_t = 0
        guard AXUIElementGetPid(focus, &pid) == .success,
              pid == app.processIdentifier else { return false }
        var element = focus
        let deadline = ProcessInfo.processInfo.systemUptime + 0.06
        for _ in 0..<4 {
            guard ProcessInfo.processInfo.systemUptime < deadline else { return false }
            // Timeout applies to this AX reference only, not the whole process.
            AXUIElementSetMessagingTimeout(element, 0.02)
            var role: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success,
                  let name = role as? String else { return false }
            if ["AXOutline", "AXTable", "AXList", "AXBrowser"].contains(name) {
                return NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
            }
            guard ["AXRow", "AXCell", "AXImage", "AXStaticText"].contains(name) else { return false }
            var parent: CFTypeRef?
            guard ProcessInfo.processInfo.systemUptime < deadline,
                  AXUIElementCopyAttributeValue(element, kAXParentAttribute as CFString, &parent) == .success,
                  let parent, CFGetTypeID(parent) == AXUIElementGetTypeID() else { return false }
            element = parent as! AXUIElement
        }
        return false
    }

    static func route(key: Int64, flags: CGEventFlags) -> ShortcutAction? {
        if flags == [.maskControl, .maskShift] && key == 9 {
            guard fileFocus() else { return nil }
            return ShortcutAction(key: 9, flags: [.maskAlternate, .maskCommand], repeats: false)
        }
        guard flags.isEmpty, [36, 120, 117, 51].contains(key), fileFocus() else { return nil }
        switch key {
        case 36: return ShortcutAction(key: 31, flags: .maskCommand, repeats: false)
        case 120: return ShortcutAction(key: 36, flags: [], repeats: false)
        case 117, 51: return ShortcutAction(key: 51, flags: .maskCommand, repeats: false)
        default: return nil
        }
    }
}
