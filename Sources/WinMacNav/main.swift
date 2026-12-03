import AppKit
import ApplicationServices
import Darwin

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let engine = InputEngine()
    private let quickInformation = QuickInformation()
    private var item: NSStatusItem!
    private var resumeMapping = false
    private var swappedModifiers: Bool {
        UserDefaults.standard.bool(forKey: "swappedModifiers")
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        quickInformation.start(button: item.button)
        engine.onDisabled = { [weak self] in self?.quickInformation.setMappingEnabled(false) }
        let menu = NSMenu()
        menu.addItem(withTitle: "Enable keyboard mapping", action: #selector(toggleMapping), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "").target = self
        item.menu = menu
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        center.addObserver(self, selector: #selector(didTerminateApplication), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        if CommandLine.arguments.contains("--enable") { enable(interactive: false) }
    }
    private func message(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(toggleMapping) {
            menuItem.title = engine.isEnabled ? "Disable keyboard mapping" : "Enable keyboard mapping"
        }
        return true
    }
    @objc private func toggleMapping() {
        if engine.isEnabled {
            resumeMapping = false
            engine.stop()
            quickInformation.setMappingEnabled(false)
        } else {
            enable(interactive: true)
        }
    }
    private func enable(interactive: Bool) {
        guard AXIsProcessTrusted() else {
            if interactive { SettingsNavigation.openPrivacy(.accessibility) }
            return
        }
        guard CGPreflightListenEventAccess() else {
            if interactive { SettingsNavigation.openPrivacy(.inputMonitoring) }
            return
        }
        let started = engine.start(swappedModifiers: swappedModifiers)
        quickInformation.setMappingEnabled(started)
        if interactive && !started {
            message("Keyboard mapping unavailable", "The event tap could not be started. Mapping remains off. Try quitting and reopening WinMacNav.")
        }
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
            enable(interactive: false)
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
