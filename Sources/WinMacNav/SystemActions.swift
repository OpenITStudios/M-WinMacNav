import AppKit
import ApplicationServices

enum SystemActions {
    static let eventMarker: Int64 = 0x574D4E4156
    private static func post(_ down: CGEvent, _ up: CGEvent) {
        for event in [down, up] {
            event.setIntegerValueField(.eventSourceUserData, value: eventMarker)
            event.post(tap: .cghidEventTap)
        }
    }
    static func releaseKey(_ key: Int64, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .privateState),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(truncatingIfNeeded: key), keyDown: false) else { return }
        up.flags = flags
        up.setIntegerValueField(.eventSourceUserData, value: eventMarker)
        up.post(tap: .cghidEventTap)
    }
    static func spotlight() {
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 49, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 49, keyDown: false) else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        post(down, up)
    }
    static func showDesktop() {
        // Native Show Desktop shortcut; user customization may change it.
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 103, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 103, keyDown: false) else { return }
        post(down, up)
    }
    static func finder() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser)
    }
}
