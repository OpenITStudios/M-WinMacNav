import ApplicationServices

enum FinderNavigation {
    static func route(key: Int64, flags: CGEventFlags) -> ShortcutAction? {
        guard flags.isEmpty, [36, 120, 117].contains(key) else { return nil }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.05)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let focus = value as! AXUIElement
        var role: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focus, kAXRoleAttribute as CFString, &role) == .success,
              let name = role as? String, ["AXOutline", "AXTable", "AXList", "AXBrowser"].contains(name) else { return nil }
        switch key {
        case 36: return ShortcutAction(key: 31, flags: .maskCommand)
        case 120: return ShortcutAction(key: 36, flags: [])
        case 117: return ShortcutAction(key: 51, flags: .maskCommand)
        default: return nil
        }
    }
}
