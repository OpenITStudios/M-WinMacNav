import AppKit

final class ContextMenu: NSObject {
    private let directory: URL
    private var activeMenu: NSMenu?
    func cancel() { activeMenu?.cancelTracking() }
    init(directory: URL) { self.directory = directory }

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
        menu.addItem(new)
        activeMenu = menu
        defer { activeMenu = nil }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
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
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            let url = try ContextFileActions.create(kind, in: directory, name: field.stringValue)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }
}
