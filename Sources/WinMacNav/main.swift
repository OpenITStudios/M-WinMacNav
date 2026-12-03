import AppKit
import ApplicationServices
import Darwin

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let engine = InputEngine()
    private let quickInformation = QuickInformation()
    private var item: NSStatusItem!
    private var layoutItem: NSMenuItem!
    private var resumeMapping = false
    private var swappedModifiers: Bool {
        UserDefaults.standard.bool(forKey: "swappedModifiers")
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        quickInformation.start(button: item.button)
        engine.onDisabled = { [weak self] in self?.quickInformation.setMappingEnabled(false) }
        let menu = NSMenu()
        menu.addItem(withTitle: "Enable keyboard mapping", action: #selector(enable), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Disable keyboard mapping", action: #selector(disable), keyEquivalent: "").target = self
        layoutItem = menu.addItem(withTitle: "Use swapped Command and Control", action: #selector(toggleLayout), keyEquivalent: "")
        layoutItem.target = self
        layoutItem.state = swappedModifiers ? .on : .off
        menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Open Mouse Settings", action: #selector(mouseSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Windows-like Desktop Setup", action: #selector(desktopSetup), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Open Desktop & Dock Settings", action: #selector(dockSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Preview Windows-like Dock settings", action: #selector(planSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Apply Dock settings", action: #selector(applySettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Restore Dock settings", action: #selector(restoreSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Diagnostics", action: #selector(diagnostics), keyEquivalent: "").target = self
        item.menu = menu
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(didTerminateApplication), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        if CommandLine.arguments.contains("--enable") { enable() }
    }
    private func message(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
    @objc private func planSettings() { message("Dock settings", DockPreferences.plan()) }
    @objc private func applySettings() {
        let alert = NSAlert()
        alert.messageText = "Apply Dock settings?"
        alert.informativeText = DockPreferences.plan() + "\nOriginal values are saved locally. Changes may require logout."
        alert.addButton(withTitle: "Apply")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do { try DockPreferences.apply(); message("Preferences saved", "Changes may require logout.") }
        catch { message("Apply failed", error.localizedDescription) }
    }
    @objc private func restoreSettings() {
        do { let result = try DockPreferences.restore(); message("Restore", result) }
        catch { message("Restore failed", error.localizedDescription) }
    }
    @objc private func diagnostics() {
        message("Diagnostics", "Accessibility: \(AXIsProcessTrusted())\nInput Monitoring: \(CGPreflightListenEventAccess())\nKeyboard layout: \(swappedModifiers ? "Swapped Command/Control" : "Default modifiers")\n\(DockPreferences.plan())")
    }
    @objc private func desktopSetup() {
        let alert = NSAlert()
        alert.messageText = "Windows-like Desktop Setup"
        alert.informativeText = SettingsNavigation.desktopGuide
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Close")
        if alert.runModal() == .alertFirstButtonReturn { SettingsNavigation.openSystemSettings() }
    }
    @objc private func mouseSettings() { SettingsNavigation.openMouse() }
    @objc private func dockSettings() { SettingsNavigation.openDock() }
    @objc private func toggleLayout() {
        // Do not mutate macOS preferences. Changing interpretation stops mapping
        // until the user explicitly enables it again with the matching layout.
        disable()
        UserDefaults.standard.set(!swappedModifiers, forKey: "swappedModifiers")
        layoutItem.state = swappedModifiers ? .on : .off
    }
    @objc private func enable() {
        guard AXIsProcessTrusted(), CGPreflightListenEventAccess() else {
            let alert = NSAlert()
            alert.messageText = "Permissions required"
            alert.informativeText = "Allow Accessibility and Input Monitoring in System Settings, then enable again."
            alert.runModal()
            return
        }
        let started = engine.start(swappedModifiers: swappedModifiers)
        quickInformation.setMappingEnabled(started)
        if !started { message("Keyboard mapping unavailable", "The event tap could not be started. Mapping remains off. Check permissions and try again.") }
    }
    @objc private func disable() {
        resumeMapping = false
        engine.stop()
        quickInformation.setMappingEnabled(false)
    }
    @objc private func willSleep(_ notification: Notification) {
        resumeMapping = engine.isEnabled
        engine.stop()
        quickInformation.setMappingEnabled(false)
        quickInformation.suspend()
    }
    @objc private func didTerminateApplication(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        WindowEngine.shared.removeTerminated(pid: app.processIdentifier)
        WindowSwitcher.shared.removeTerminated(pid: app.processIdentifier)
    }
    @objc private func didWake(_ notification: Notification) {
        quickInformation.resume()
        if resumeMapping {
            resumeMapping = false
            let ready = AXIsProcessTrusted() && CGPreflightListenEventAccess()
            quickInformation.setMappingEnabled(ready && engine.start(swappedModifiers: swappedModifiers))
        }
    }
    @objc private func quit() { engine.stop(); NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        quickInformation.stop()
        engine.stop()
    }
}
// Hold one advisory lock for the process lifetime. Never unlink it.
func acquireInstanceLock() -> Int32? {
    let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/WinMacNav", isDirectory: true)
    do { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
    catch {
        fputs("WinMacNav: cannot create instance lock directory: \(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
    let path = directory.appendingPathComponent("instance.lock").path
    let descriptor = open(path, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
    guard descriptor >= 0 else {
        perror("WinMacNav: open instance lock")
        exit(EXIT_FAILURE)
    }
    if flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
        let reason = errno
        close(descriptor)
        if reason == EWOULDBLOCK { return nil }
        errno = reason
        perror("WinMacNav: acquire instance lock")
        exit(EXIT_FAILURE)
    }
    return descriptor
}
guard let instanceLock = acquireInstanceLock() else { exit(EXIT_SUCCESS) }
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
close(instanceLock)
