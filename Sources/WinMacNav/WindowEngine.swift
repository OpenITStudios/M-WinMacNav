import AppKit
import ApplicationServices

final class WindowEngine {
    static let shared = WindowEngine()
    enum Command { case left, right, maximize, restoreOrMinimize, close }
    struct Target {
        let app: NSRunningApplication
        let window: AXUIElement
    }
    private var saved: [(target: Target, frame: CGRect)] = []
    func clearHistory() { saved.removeAll() }
    func removeTerminated(pid: pid_t) {
        saved.removeAll { $0.target.app.processIdentifier == pid || $0.target.app.isTerminated }
    }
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
        let element = value as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.05)
        return element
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
    func focusedTarget() -> Target? {
        guard AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(owner, 0.02)
        guard let window = element(owner, kAXFocusedWindowAttribute),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else { return nil }
        return Target(app: app, window: window)
    }
    func perform(_ command: Command, target: Target) {
        guard !target.app.isTerminated, let current = focusedTarget(),
              current.app.processIdentifier == target.app.processIdentifier,
              CFEqual(current.window, target.window) else { return }
        let window = target.window
        saved.removeAll { $0.target.app.isTerminated }
        if command == .close {
            if let button = element(window, kAXCloseButtonAttribute) { AXUIElementPerformAction(button, kAXPressAction as CFString) }
            return
        }
        if command == .restoreOrMinimize {
            if let index = saved.firstIndex(where: { CFEqual($0.target.window, window) }) {
                if setFrame(window, saved[index].frame) { saved.remove(at: index) }
            } else {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
            }
            return
        }
        guard let original = frame(window), var destination = workArea(for: original) else { return }
        if command == .left || command == .right {
            destination.size.width /= 2
            if command == .right { destination.origin.x += destination.width }
        }
        if setFrame(window, destination) {
            if !saved.contains(where: { CFEqual($0.target.window, window) }) {
                if saved.count >= 64 { saved.removeFirst() }
                saved.append((current, original))
            }
        } else {
            _ = setFrame(window, original)
        }
    }
}
