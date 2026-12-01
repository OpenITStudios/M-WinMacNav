import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let engine = InputEngine()
    private var item: NSStatusItem!
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "WinMacNav OFF"
        engine.onDisabled = { [weak self] in self?.item.button?.title = "WinMacNav OFF" }
        let menu = NSMenu()
        menu.addItem(withTitle: "Enable keyboard mapping", action: #selector(enable), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Disable keyboard mapping", action: #selector(disable), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Open Mouse Settings", action: #selector(mouseSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Open Desktop & Dock Settings", action: #selector(dockSettings), keyEquivalent: "").target = self
        item.menu = menu
    }
    @objc private func mouseSettings() { SettingsNavigation.openMouse() }
    @objc private func dockSettings() { SettingsNavigation.openDock() }
    @objc private func enable() {
        guard AXIsProcessTrusted(), CGPreflightListenEventAccess() else {
            let alert = NSAlert()
            alert.messageText = "Permissions required"
            alert.informativeText = "Allow Accessibility and Input Monitoring in System Settings, then enable again."
            alert.runModal()
            return
        }
        item.button?.title = engine.start() ? "WinMacNav ON" : "WinMacNav OFF"
    }
    @objc private func disable() { engine.stop(); item.button?.title = "WinMacNav OFF" }
    @objc private func quit() { engine.stop(); NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) { engine.stop() }
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
