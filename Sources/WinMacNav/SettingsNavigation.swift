import AppKit

enum SettingsNavigation {
    static let desktopGuide = """
    Desktop & Dock: position Bottom, auto-hide Off, magnification Off, recent apps Off, minimize into application icon On, Scale effect.
    Menu Bar (or Control Center / Desktop & Dock, depending on macOS): automatically hide and show the menu bar — Never (to keep Quick Information visible).
    Stage Manager: Off. Hot Corners: set each corner to —.
    Record your previous manual settings before changing them. Restore Dock settings only restores the six preferences applied by WinMacNav.
    """
    static func openSystemSettings() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }
    static func openMouse() { open("x-apple.systempreferences:com.apple.Mouse-Settings.extension") }
    static func openDock() { open("x-apple.systempreferences:com.apple.Desktop-Settings.extension") }
    private static func open(_ address: String) {
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }
    static func openActivityMonitor() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }
}
