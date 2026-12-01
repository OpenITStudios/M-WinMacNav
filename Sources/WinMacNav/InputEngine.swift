import AppKit
import ApplicationServices

// Initial mapping is explicitly opt-in and restricted to known GUI applications.
// Quartz does not establish physical device identity; this is not device-specific.
final class InputEngine {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var mapped: [Int64: (flags: CGEventFlags, key: Int64)] = [:]
    private let editing: Set<Int64> = [0, 6, 7, 8, 9, 1, 3, 35] // A Z X C V S F P
    private let allowed: Set<String> = ["com.apple.TextEdit", "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox"]
    private let modifiers: CGEventFlags = [.maskControl, .maskCommand, .maskAlternate, .maskShift]
    func start() -> Bool {
        if tap != nil { return true }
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
        guard let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, allowed.contains(bundle) else { return event }
        let flags = event.flags.intersection(modifiers)
        var output: CGEventFlags?
        if flags == .maskControl && editing.contains(key) {
            output = .maskCommand
        } else if flags == [.maskCommand, .maskShift] && key == 1 {
            // Win+Shift+S -> native region capture to clipboard (Cmd+Ctrl+Shift+4).
            event.setIntegerValueField(.keyboardEventKeycode, value: 21)
            // Key identity must also be translated on release; handled separately below.
            output = [.maskCommand, .maskControl, .maskShift]
        }
        if let output {
            let translated = event.flags.subtracting(modifiers).union(output)
            mapped[key] = (translated, event.getIntegerValueField(.keyboardEventKeycode))
            event.flags = translated
        }
        return event
    }
}
