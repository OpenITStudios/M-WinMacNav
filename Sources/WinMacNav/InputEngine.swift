import AppKit
import ApplicationServices

// Initial mapping is explicitly opt-in and restricted to known GUI applications.
// Quartz does not establish physical device identity; this is not device-specific.
final class InputEngine {
    private var winCandidate: Int64?
    private var swappedModifiers = false
    private var generation = 0
    private var enabled = false
    var isEnabled: Bool { enabled }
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
    private var mapped: [Int64: (flags: CGEventFlags, key: Int64, repeats: Bool, pid: pid_t?, inputFlags: CGEventFlags)] = [:]
    private let modifiers: CGEventFlags = [.maskControl, .maskCommand, .maskAlternate, .maskShift]
    func start(swappedModifiers: Bool) -> Bool {
        if enabled, let tap, CGEvent.tapIsEnabled(tap: tap) { return true }
        stop()
        self.swappedModifiers = swappedModifiers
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
        guard CGEvent.tapIsEnabled(tap: port) else { stop(); return false }
        return true
    }
    private func resetInput() {
        generation += 1
        // Best-effort paired release before clearing translated key state.
        // The later physical release passes through after reset.
        for mapping in mapped.values {
            SystemActions.releaseKey(mapping.key, flags: mapping.flags)
        }
        mapped.removeAll()
        consumed.removeAll()
        winCandidate = nil
        cancelSwitch()
    }
    func stop() {
        enabled = false
        resetInput()
        WindowSwitcher.shared.stopTracking()
        WindowEngine.shared.clearHistory()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil; source = nil
    }
    private func translate(_ action: ShortcutAction, key: Int64, event: CGEvent, pid: pid_t? = nil) -> CGEvent {
        let flags = event.flags.subtracting(modifiers).union(action.flags)
        let inputFlags = ShortcutRouter.logicalFlags(event.flags.intersection(modifiers), swapped: swappedModifiers)
        mapped[key] = (flags, action.key, action.repeats, pid, inputFlags)
        event.flags = flags
        event.setIntegerValueField(.keyboardEventKeycode, value: action.key)
        return event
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
            let flags = ShortcutRouter.logicalFlags(event.flags.intersection(modifiers), swapped: swappedModifiers)
            if switching && !flags.contains(.maskAlternate) {
                switching = false
                enqueueSwitch { WindowSwitcher.shared.commit() }
            }
            // macOS may report the physical or remapped modifier keycode.
            let windowsKey = key == 55 || key == 54 || (swappedModifiers && (key == 59 || key == 62))
            if flags.isEmpty && winCandidate == key {
                winCandidate = nil
                enqueue { SystemActions.spotlight() }
            } else {
                winCandidate = windowsKey && flags == .maskCommand && winCandidate == nil ? key : nil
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
        let flags = ShortcutRouter.logicalFlags(event.flags.intersection(modifiers), swapped: swappedModifiers)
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
            guard ShortcutRouter.permitsRepeat(repeatable: mapping.repeats,
                                               original: mapping.inputFlags, current: flags) else { return nil }
            if let pid = mapping.pid, NSWorkspace.shared.frontmostApplication?.processIdentifier != pid { return nil }
            event.flags = mapping.flags
            event.setIntegerValueField(.keyboardEventKeycode, value: mapping.key)
            return event
        }
        // A repeated key that began before enable must not start a new action.
        if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 && !consumed.contains(key) {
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
            guard let target = WindowEngine.shared.focusedTarget() else { return event }
            enqueue { WindowEngine.shared.perform(command, target: target) }
            consumed.insert(key)
            return nil
        }
        if let action = ShortcutRouter.globalRoute(key: key, flags: flags) {
            return translate(action, key: key, event: event)
        }
        guard ShortcutRouter.requiresContext(key: key, flags: flags) else { return event }
        // Resolve live context only for candidate shortcuts, rather than cache a
        // possibly stale Finder/terminal focus across application changes.
        guard let app = NSWorkspace.shared.frontmostApplication else { return event }
        let bundle = app.bundleIdentifier
        if bundle == "com.apple.finder", let action = FinderNavigation.route(key: key, flags: flags) {
            return translate(action, key: key, event: event, pid: app.processIdentifier)
        }
        guard let action = ShortcutRouter.route(key: key, flags: flags, bundle: bundle) else { return event }
        return translate(action, key: key, event: event, pid: app.processIdentifier)
    }
}
