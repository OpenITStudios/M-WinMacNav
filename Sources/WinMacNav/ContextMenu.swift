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
        do {
            let url = try ContextFileActions.create(kinds[sender.tag], in: directory)
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            let alert = NSAlert(error: error)
            alert.runModal()
        }
    }
}
