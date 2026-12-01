import AppKit

final class ContextMenu: NSObject {
    private let directory: URL
    private let nativePoint: CGPoint
    private var cancelled = false
    private var activeMenu: NSMenu?
    func cancel() { cancelled = true; activeMenu?.cancelTracking() }
    init(directory: URL, nativePoint: CGPoint) { self.directory = directory; self.nativePoint = nativePoint }

    func show() {
        let menu = NSMenu()
        let new = NSMenuItem(title: "New", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for (index, title) in ["Folder", "Text Document", "Markdown File"].enumerated() {
            let item = NSMenuItem(title: title, action: #selector(create(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            submenu.addItem(item)
        }
        new.submenu = submenu
        menu.autoenablesItems = false
        let paste = NSMenuItem(title: "Paste", action: nil, keyEquivalent: "")
        paste.isEnabled = false
        menu.addItem(paste)
        menu.addItem(.separator())
        menu.addItem(new)
        menu.addItem(.separator())
        let terminal = NSMenuItem(title: "Open in Terminal", action: #selector(openTerminal), keyEquivalent: "")
        terminal.target = self
        menu.addItem(terminal)
        let reveal = NSMenuItem(title: "Open Folder", action: #selector(openFolder), keyEquivalent: "")
        reveal.target = self
        menu.addItem(reveal)
        let native = NSMenuItem(title: "More Options (macOS)", action: #selector(nativeOptions), keyEquivalent: "")
        native.target = self
        menu.addItem(.separator())
        menu.addItem(native)
        activeMenu = menu
        defer { activeMenu = nil }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func nativeOptions() {
        guard !cancelled else { return }
        SystemActions.replayRightClick(at: nativePoint)
    }

    @objc private func openTerminal() {
        guard !cancelled else { return }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
        NSWorkspace.shared.open([directory], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
    }

    @objc private func openFolder() {
        guard !cancelled else { return }
        NSWorkspace.shared.open(directory)
    }

    @objc private func create(_ sender: NSMenuItem) {
        let kinds: [ContextFileActions.Kind] = [.folder, .text, .markdown]
        guard kinds.indices.contains(sender.tag) else { return }
        let kind = kinds[sender.tag]
        let alert = NSAlert()
        alert.messageText = "New " + sender.title
        alert.informativeText = "Enter a name."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = kind.stem
        alert.accessoryView = field
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn, !cancelled else { return }
        do {
            let url = try ContextFileActions.create(kind, in: directory, name: field.stringValue)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }
}
