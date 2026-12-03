import AppKit
import ApplicationServices

// Initial mapping is explicitly opt-in and restricted to known GUI applications.
// Quartz does not establish physical device identity; this is not device-specific.
final class InputEngine {
    private var winCandidate: Int64?
    private var windowsUsesControl = false
    private var generation = 0
    private var enabled = false
    private var lastRecovery: TimeInterval = -.infinity
    var onDisabled: (() -> Void)?
    private func enqueue(_ action: @escaping () -> Void) {
        let token = generation
        DispatchQueue.main.async { [weak self] in
            guard let self, self.enabled, self.generation == token else { return }
            action()
        }
    }
    private var switching = false
    private var switchPending = false
    private var switchEpoch = 0
    private func enqueueSwitch(_ action: @escaping () -> Void) {
        let epoch = switchEpoch
        enqueue { [weak self] in
            guard self?.switchEpoch == epoch else { return }
            action()
        }
    }
    private func cancelSwitch() {
        switching = false
        switchPending = false
        switchEpoch += 1
        WindowSwitcher.shared.cancel()
    }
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
        guard let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            tap = nil
            return false
        }
        source = runLoopSource
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        lastRecovery = -.infinity
        enabled = true
        WindowSwitcher.shared.startTracking()
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }
    private func resetInput() {
        generation += 1
        mapped.removeAll()
        consumed.removeAll()
        winCandidate = nil
        cancelSwitch()
    }
    func stop() {
        enabled = false
        resetInput()
        WindowSwitcher.shared.stopTracking()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil; source = nil
    }
    private func translate(_ action: ShortcutAction, key: Int64, event: CGEvent) -> CGEvent {
        let flags = event.flags.subtracting(modifiers).union(action.flags)
        mapped[key] = (flags, action.key)
        event.flags = flags
        event.setIntegerValueField(.keyboardEventKeycode, value: action.key)
        return event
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
            guard enabled else { return event }
            let hadActiveKeys = !mapped.isEmpty || !consumed.isEmpty || switching || winCandidate != nil
            resetInput()
            // Recover once per cooldown only after a timeout with no active mapping.
            // User/system-requested disable, missing permission and repeat failures stay off.
            let now = ProcessInfo.processInfo.systemUptime
            if type == .tapDisabledByTimeout, !hadActiveKeys, now - lastRecovery >= 30,
               AXIsProcessTrusted(), CGPreflightListenEventAccess(), let tap {
                lastRecovery = now
                CGEvent.tapEnable(tap: tap, enable: true)
                if CGEvent.tapIsEnabled(tap: tap) { return event }
            }
            enabled = false
            WindowSwitcher.shared.stopTracking()
            onDisabled?()
            return event
        }
        guard enabled else { return event }
        // Events emitted by our native action bridge must not enter routing again.
        if event.getIntegerValueField(.eventSourceUserData) == SystemActions.eventMarker { return event }
        if [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(type) {
            winCandidate = nil
            if switchPending { cancelSwitch() }
            return event
        }
        let key = event.getIntegerValueField(.keyboardEventKeycode)
        if type == .flagsChanged {
            let flags = event.flags.intersection(modifiers)
            if switching && !flags.contains(.maskAlternate) {
                switching = false
                enqueueSwitch { WindowSwitcher.shared.commit() }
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
        let flags = event.flags.intersection(modifiers)
        let isSwitch = key == 48 && (flags == .maskAlternate || flags == [.maskAlternate, .maskShift])
        if !isSwitch && switchPending {
            let swallowEscape = key == 53 && (switching || WindowSwitcher.shared.hasSession)
            cancelSwitch()
            if swallowEscape {
                consumed.insert(key)
                return nil
            }
        }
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
        if windowsUsesControl && key == 1 && (flags == [.maskControl, .maskShift] || flags == [.maskCommand, .maskShift]) {
            return event
        }
        if isSwitch {
            let reverse = flags.contains(.maskShift)
            if !switching && switchPending { cancelSwitch() }
            switching = true
            switchPending = true
            consumed.insert(key)
            enqueueSwitch { WindowSwitcher.shared.step(reverse: reverse) }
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
            guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return event }
            enqueue { WindowEngine.shared.perform(command, expectedPID: pid) }
            consumed.insert(key)
            return nil
        }
        if let action = ShortcutRouter.globalRoute(key: key, flags: flags) {
            return translate(action, key: key, event: event)
        }
        guard ShortcutRouter.requiresContext(key: key, flags: flags) else { return event }
        // Resolve live context only for candidate shortcuts, rather than cache a
        // possibly stale Finder/terminal focus across application changes.
        let bundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if bundle == "com.apple.finder", let action = FinderNavigation.route(key: key, flags: flags) {
            return translate(action, key: key, event: event)
        }
        guard let action = ShortcutRouter.route(key: key, flags: flags, bundle: bundle) else { return event }
        return translate(action, key: key, event: event)
    }
}
