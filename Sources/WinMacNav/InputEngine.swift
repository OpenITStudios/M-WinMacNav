import AppKit
import ApplicationServices

// Initial mapping is explicitly opt-in and restricted to known GUI applications.
// Quartz does not establish physical device identity; this is not device-specific.
final class InputEngine {
    private var winCandidate: Int64?
    private var windowsUsesControl = false
    private var generation = 0
    private var enabled = false
    var onDisabled: (() -> Void)?
    private func enqueue(_ action: @escaping () -> Void) {
        let token = generation
        DispatchQueue.main.async { [weak self] in
            guard let self, self.enabled, self.generation == token else { return }
            action()
        }
    }
    private var switching = false
    private var consumed = Set<Int64>()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var mapped: [Int64: (flags: CGEventFlags, key: Int64)] = [:]
    private let modifiers: CGEventFlags = [.maskControl, .maskCommand, .maskAlternate, .maskShift]
    func start() -> Bool {
        if let tap, CGEvent.tapIsEnabled(tap: tap) { return true }
        stop()
        windowsUsesControl = Self.hasSwappedCommandAndControl()
        let mask = (CGEventMask(1) << CGEventType.leftMouseDown.rawValue) | (CGEventMask(1) << CGEventType.rightMouseDown.rawValue) | (CGEventMask(1) << CGEventType.otherMouseDown.rawValue) | (CGEventMask(1) << CGEventType.flagsChanged.rawValue) | (CGEventMask(1) << CGEventType.keyDown.rawValue) | (CGEventMask(1) << CGEventType.keyUp.rawValue)
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            return Unmanaged<InputEngine>.fromOpaque(context).takeUnretainedValue().handle(type, event).map { Unmanaged.passUnretained($0) }
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        tap = port
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
        enabled = true
        WindowSwitcher.shared.startTracking()
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }
    func stop() {


        enabled = false; generation += 1
        WindowSwitcher.shared.stopTracking()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil; source = nil; mapped.removeAll(); consumed.removeAll(); winCandidate = nil; switching = false; WindowSwitcher.shared.cancel()
    }
    private static func hasSwappedCommandAndControl() -> Bool {
        let preferences = CFPreferencesCopyMultiple(nil, kCFPreferencesAnyApplication,
                                                     kCFPreferencesCurrentUser, kCFPreferencesCurrentHost) as? [String: Any]
        let leftCommand: UInt64 = 0x7000000E3
        let leftControl: UInt64 = 0x7000000E0
        return preferences?.contains { key, value in
            guard key.hasPrefix("com.apple.keyboard.modifiermapping."),
                  let mappings = value as? [[String: NSNumber]] else { return false }
            func maps(_ source: UInt64, to destination: UInt64) -> Bool {
                mappings.contains {
                    $0["HIDKeyboardModifierMappingSrc"]?.uint64Value == source &&
                    $0["HIDKeyboardModifierMappingDst"]?.uint64Value == destination
                }
            }
            return maps(leftCommand, to: leftControl) && maps(leftControl, to: leftCommand)
        } ?? false
    }
    private func handle(_ type: CGEventType, _ event: CGEvent) -> CGEvent? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {

            mapped.removeAll(); consumed.removeAll(); winCandidate = nil; switching = false; WindowSwitcher.shared.cancel()

            enabled = false; generation += 1
            WindowSwitcher.shared.stopTracking()
            onDisabled?()
            // Fail open; require explicit disable/enable to restart.
            return event
        }
        guard enabled else { return event }
        // Events emitted by our native action bridge must not enter routing again.
        if event.getIntegerValueField(.eventSourceUserData) == SystemActions.eventMarker { return event }
        if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type) {
            winCandidate = nil
            return event
        }
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .flagsChanged {
            let flags = event.flags.intersection(modifiers)
            if switching && !flags.contains(.maskAlternate) {
                switching = false
                enqueue { WindowSwitcher.shared.commit() }
            }
            let windowsFlag: CGEventFlags = windowsUsesControl ? .maskControl : .maskCommand
            let windowsKey = key == 55 || key == 54 || (windowsUsesControl && (key == 59 || key == 62))
            if flags.isEmpty && winCandidate == key {
                winCandidate = nil
                enqueue { SystemActions.spotlight() }
            } else {
                winCandidate = windowsKey && flags == windowsFlag && winCandidate == nil ? key : nil
            }
            return event
        }
        if type == .keyDown { winCandidate = nil }
        if type == .keyUp {
            if consumed.remove(key) != nil { return nil }
            if let mapping = mapped.removeValue(forKey: key) { event.flags = mapping.flags; event.setIntegerValueField(.keyboardEventKeycode, value: mapping.key) }
            return event
        }
        guard type == .keyDown else { return event }
        if let mapping = mapped[key] {
            if (key == 1 && mapping.key == 21) || ((key == 117 || key == 51) && mapping.key == 51) { return nil }
            event.flags = mapping.flags
            event.setIntegerValueField(.keyboardEventKeycode, value: mapping.key)
            return event
        }
        // A repeated key that began before enable must not start a new action.
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 && !consumed.contains(key) {
            return event
        }
        let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let flags = event.flags.intersection(modifiers)
        if windowsUsesControl && key == 1 && (flags == [.maskControl, .maskShift] || flags == [.maskCommand, .maskShift]) {
            return event
        }
        if switching && key == 53 {
            switching = false
            consumed.insert(key)
            enqueue { WindowSwitcher.shared.cancel() }
            return nil
        }
        if key == 48 && (flags == .maskAlternate || flags == [.maskAlternate, .maskShift]) {
            let reverse = flags.contains(.maskShift)
            switching = true
            consumed.insert(key)
            enqueue { WindowSwitcher.shared.step(reverse: reverse) }
            return nil
        }
        if consumed.contains(key) { return nil }
        if flags == [.maskControl, .maskShift] && key == 53 {
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                enqueue { SettingsNavigation.openActivityMonitor() }
            }
            consumed.insert(key)
            return nil
        }
        if flags == .maskCommand && key == 2 {
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                enqueue { SystemActions.showDesktop() }
            }
            consumed.insert(key)
            return nil
        }
        if flags == .maskCommand && key == 14 {
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                enqueue { SystemActions.finder() }
            }
            consumed.insert(key)
            return nil
        }
        if let command = WindowEngine.command(key: key, flags: flags) {
            if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                enqueue { WindowEngine.shared.perform(command) }
            }
            consumed.insert(key)
            return nil
        }
        if bundle == "com.apple.finder", let action = FinderNavigation.route(key: key, flags: flags) {
            let translated = event.flags.subtracting(modifiers).union(action.flags)
            mapped[key] = (translated, action.key)
            event.flags = translated
            event.setIntegerValueField(.keyboardEventKeycode, value: action.key)
            return event
        }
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
