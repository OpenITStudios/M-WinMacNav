import AppKit
import ApplicationServices

final class WindowSwitcher {
    static let shared = WindowSwitcher()
    private struct Entry {
        let app: NSRunningApplication
        let window: AXUIElement
        let title: String
    }
    private var entries: [Entry] = []
    private var index = 0
    private var panel: NSPanel?
    private var rows: [(icon: NSImageView, label: NSTextField)] = []
    private var rowPIDs: [pid_t?] = []
    private var recent: [AXUIElement] = []
    private var activationToken: NSObjectProtocol?
    private var focusObserver: AXObserver?
    private var observedApp: AXUIElement?
    func startTracking() {
        guard activationToken == nil else { return }
        activationToken = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.observeFront()
        }
        observeFront()
    }
    func stopTracking() {
        if let activationToken { NSWorkspace.shared.notificationCenter.removeObserver(activationToken) }
        activationToken = nil
        detachFocus()
        recent.removeAll()
    }
    private func detachFocus() {
        if let observer = focusObserver {
            if let observedApp { AXObserverRemoveNotification(observer, observedApp, kAXFocusedWindowChangedNotification as CFString) }
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        focusObserver = nil; observedApp = nil
    }
    private func observeFront() {
        detachFocus()
        rememberFront()
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        var observer: AXObserver?
        guard AXObserverCreate(app.processIdentifier, { _, _, _, context in
            guard let context else { return }
            Unmanaged<WindowSwitcher>.fromOpaque(context).takeUnretainedValue().rememberFront()
        }, &observer) == .success, let observer else { return }
        guard AXObserverAddNotification(observer, owner, kAXFocusedWindowChangedNotification as CFString, Unmanaged.passUnretained(self).toOpaque()) == .success else { return }
        focusObserver = observer; observedApp = owner
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }
    private func remember(_ window: AXUIElement) {
        recent.removeAll { CFEqual($0, window) }
        recent.insert(window, at: 0)
        if recent.count > 64 { recent.removeLast() }
    }
    private func rememberFront() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        let owner = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(owner, 0.1)
        guard let value = attribute(owner, kAXFocusedWindowAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return }
        remember(value as! AXUIElement)
    }
    private func ranked(_ entries: [Entry]) -> [Entry] {
        entries.enumerated().map { index, entry in
            (index: index, entry: entry, rank: recent.firstIndex { CFEqual($0, entry.window) } ?? Int.max)
        }.sorted { a, b in
            a.rank == b.rank ? a.index < b.index : a.rank < b.rank
        }.map { $0.entry }
    }
    private func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }
    private func collect() -> [Entry] {
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated
        }.sorted { a, b in
            if a.processIdentifier == front { return b.processIdentifier != front }
            if b.processIdentifier == front { return false }
            return a.processIdentifier < b.processIdentifier
        }
        var result: [Entry] = []
        for app in apps {
            let owner = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(owner, 0.1)
            guard let windows = attribute(owner, kAXWindowsAttribute) as? [AXUIElement] else { continue }
            let focused = attribute(owner, kAXFocusedWindowAttribute)
            let ordered = windows.sorted { a, b in
                guard let focused else { return false }
                return CFEqual(a, focused) && !CFEqual(b, focused)
            }
            for window in ordered {
                guard (attribute(window, kAXRoleAttribute) as? String) == kAXWindowRole else { continue }
                let title = attribute(window, kAXTitleAttribute) as? String ?? ""
                result.append(Entry(app: app, window: window, title: title.isEmpty ? (app.localizedName ?? "Window") : title))
                if result.count == 64 { return result }
            }
        }
        return result
    }
    func step(reverse: Bool) {
        if entries.isEmpty {
            rememberFront()
            entries = ranked(collect())
            guard !entries.isEmpty else { return }
            index = 0
        }
        index = (index + (reverse ? entries.count - 1 : 1)) % entries.count
        render()
    }
    private func render() {
        let width: CGFloat = 420
        let count = min(entries.count, 7)
        let height = CGFloat(count * 44 + 24)
        let p = panel ?? NSPanel(contentRect: CGRect(x: 0, y: 0, width: width, height: height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.level = .floating
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if rows.count != count {
            let stack = NSStackView()
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 4
            stack.edgeInsets = NSEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
            rows.removeAll()
            rowPIDs = Array(repeating: nil, count: count)
            for _ in 0..<count {
                let icon = NSImageView()
                icon.widthAnchor.constraint(equalToConstant: 30).isActive = true
                icon.heightAnchor.constraint(equalToConstant: 30).isActive = true
                let label = NSTextField(labelWithString: "")
                label.lineBreakMode = .byTruncatingTail
                label.maximumNumberOfLines = 1
                let row = NSStackView(views: [icon, label])
                row.orientation = .horizontal
                row.heightAnchor.constraint(equalToConstant: 40).isActive = true
                stack.addArrangedSubview(row)
                rows.append((icon, label))
            }
            p.contentView = stack
            p.setContentSize(NSSize(width: width, height: height))
        }
        let start = max(0, min(index - 3, entries.count - count))
        for slot in rows.indices {
            let i = start + slot
            let entry = entries[i]
            if rowPIDs[slot] != entry.app.processIdentifier {
                rows[slot].icon.image = entry.app.icon
                rowPIDs[slot] = entry.app.processIdentifier
            }
            rows[slot].label.stringValue = (i == index ? "›  " : "    ") + entry.title
            rows[slot].label.font = i == index ? .boldSystemFont(ofSize: 14) : .systemFont(ofSize: 14)
        }
        if !p.isVisible {
            p.center()
            p.orderFrontRegardless()
        }
        panel = p
    }
    func commit() {
        guard entries.indices.contains(index) else { cancel(); return }
        let entry = entries[index]
        cancel()
        guard !entry.app.isTerminated else { return }
        AXUIElementSetAttributeValue(entry.window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        remember(entry.window)
        entry.app.activate(options: [])
        AXUIElementPerformAction(entry.window, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(entry.window, kAXMainAttribute as CFString, kCFBooleanTrue)
    }
    func cancel() {
        panel?.orderOut(nil)
        entries.removeAll()
        // Keep only the small row views; release app icons and titles when hidden.
        for row in rows { row.icon.image = nil; row.label.stringValue = "" }
        rowPIDs = Array(repeating: nil, count: rows.count)
        index = 0
    }
}
