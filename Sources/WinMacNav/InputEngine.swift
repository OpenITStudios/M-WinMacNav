import AppKit
import ApplicationServices

// Initial mapping is explicitly opt-in and restricted to known GUI applications.
// Quartz does not establish physical device identity; this is not device-specific.
final class InputEngine {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var mapped: [Int64: (flags: CGEventFlags, key: Int64)] = [:]
    private let modifiers: CGEventFlags = [.maskControl, .maskCommand, .maskAlternate, .maskShift]
    func start() -> Bool {
        if let tap, CGEvent.tapIsEnabled(tap: tap) { return true }
        stop()
        let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue) | (CGEventMask(1) << CGEventType.keyUp.rawValue)
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            return Unmanaged.passUnretained(Unmanaged<InputEngine>.fromOpaque(context).takeUnretainedValue().handle(type, event))
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = port
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }
    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil; source = nil; mapped.removeAll()
    }
    private func handle(_ type: CGEventType, _ event: CGEvent) -> CGEvent {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            mapped.removeAll()
            // Fail open; require explicit disable/enable to restart.
            return event
        }
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .keyUp {
            if let mapping = mapped.removeValue(forKey: key) { event.flags = mapping.flags; event.setIntegerValueField(.keyboardEventKeycode, value: mapping.key) }
            return event
        }
        guard type == .keyDown else { return event }
        if let mapping = mapped[key] { event.flags = mapping.flags; event.setIntegerValueField(.keyboardEventKeycode, value: mapping.key); return event }
        let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let flags = event.flags.intersection(modifiers)
        guard let action = ShortcutRouter.route(key: key, flags: flags, bundle: bundle) else { return event }
        event.setIntegerValueField(.keyboardEventKeycode, value: action.key)
        let output: CGEventFlags? = action.flags
        if let output {
            let translated = event.flags.subtracting(modifiers).union(output)
            mapped[key] = (translated, event.getIntegerValueField(.keyboardEventKeycode))
            event.flags = translated
        }
        return event
    }
}
