import AppKit
import ApplicationServices

enum ContextResolver {
    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }
    private static func element(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return value as! AXUIElement
    }
    // Strict candidate only: no inference from the frontmost window or home directory.
    static func directory(at point: CGPoint) -> URL? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.05)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
              let hit else { return nil }
        var pid: pid_t = 0
        guard AXUIElementGetPid(hit, &pid) == .success,
              NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.apple.finder",
              let role = attribute(hit, kAXRoleAttribute) as? String,
              role == "AXScrollArea",
              let children = attribute(hit, kAXChildrenAttribute) as? [AXUIElement],
              children.isEmpty,
              let window = element(attribute(hit, kAXWindowAttribute)),
              let url = attribute(window, kAXURLAttribute) as? URL,
              url.isFileURL,
              (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { return nil }
        return url
    }
}
