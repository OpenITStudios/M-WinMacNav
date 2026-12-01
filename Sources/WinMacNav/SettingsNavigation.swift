import AppKit

enum SettingsNavigation {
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
