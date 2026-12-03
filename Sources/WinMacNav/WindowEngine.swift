import AppKit
import ApplicationServices

final class WindowEngine {
    static let shared = WindowEngine()
    enum Command { case left, right, maximize, restoreOrMinimize, close }
    private var saved: [(AXUIElement, CGRect)] = []
    static func command(key: Int64, flags: CGEventFlags) -> Command? {
        if flags == .maskAlternate && key == 118 { return .close }
        guard flags == .maskCommand else { return nil }
        switch key {
        case 123: return .left
        case 124: return .right
        case 126: return .maximize
        case 125: return .restoreOrMinimize
        default: return nil
        }
    }
    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
    private func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(parent, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
    private func frame(_ window: AXUIElement) -> CGRect? {
        guard let p = attribute(window, kAXPositionAttribute), let s = attribute(window, kAXSizeAttribute),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &point), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }
    private func setFrame(_ window: AXUIElement, _ rect: CGRect) -> Bool {
        var posWritable = DarwinBoolean(false), sizeWritable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &posWritable) == .success,
              AXUIElementIsAttributeSettable(window, kAXSizeAttribute as CFString, &sizeWritable) == .success,
              posWritable.boolValue, sizeWritable.boolValue else { return false }
        var point = rect.origin, size = rect.size
        guard let p = AXValueCreate(.cgPoint, &point), let s = AXValueCreate(.cgSize, &size) else { return false }
        guard AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, p) == .success else { return false }
        return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, s) == .success
    }
    private func workArea(for rect: CGRect) -> CGRect? {
        guard let primary = NSScreen.screens.first else { return nil }
        let top = primary.frame.maxY
        func quartz(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height) }
        let screen = NSScreen.screens.max {
            let a = quartz($0.frame).intersection(rect), b = quartz($1.frame).intersection(rect)
            return (a.isNull ? 0 : a.width * a.height) < (b.isNull ? 0 : b.width * b.height)
        }
        return screen.map { quartz($0.visibleFrame) }
    }
    func perform(_ command: Command, expectedPID: pid_t) {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier == expectedPID else { return }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(owner, 0.25)
        guard let window = element(owner, kAXFocusedWindowAttribute),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == expectedPID else { return }
        if command == .close {
            if let button = element(window, kAXCloseButtonAttribute) { AXUIElementPerformAction(button, kAXPressAction as CFString) }
            return
        }
        if command == .restoreOrMinimize {
            if let index = saved.firstIndex(where: { CFEqual($0.0, window) }) {
                if setFrame(window, saved[index].1) { saved.remove(at: index) }
            } else {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
            }
            return
        }
        guard let original = frame(window), var target = workArea(for: original) else { return }
        if command == .left || command == .right {
            target.size.width /= 2
            if command == .right { target.origin.x += target.width }
        }
        if !saved.contains(where: { CFEqual($0.0, window) }) {
            if saved.count >= 64 { saved.removeFirst() }
            saved.append((window, original))
        }
        if !setFrame(window, target) { _ = setFrame(window, original) }
    }
}
