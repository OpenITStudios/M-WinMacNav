import AppKit
import ApplicationServices

enum SystemActions {
    static func spotlight() {
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 49, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 49, keyDown: false) else { return }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
    static func finder() {
        NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser)
    }
}
