import AppKit
import ApplicationServices

final class WindowSwitcher {
    static let shared = WindowSwitcher()
    private struct Entry {
        let app: NSRunningApplication
        let window: AXUIElement
        let title: String
    }
    private struct AppSnapshot {
        let app: NSRunningApplication
        let pid: pid_t
        let name: String
    }
    private let collectionQueue = DispatchQueue(label: "WinMacNav.window-collection", qos: .userInitiated)
    private var collectionInFlight = false
    private var session: UUID?
    private var requestedFront: pid_t?
    private var offset = 0
    private var released = false
    private var entries: [Entry] = []
    var hasSession: Bool { session != nil }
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
            guard let self else { return }
            if self.hasSession, NSWorkspace.shared.frontmostApplication?.processIdentifier != self.requestedFront {
                self.cancel()
            }
            self.observeFront()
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
        AXUIElementSetMessagingTimeout(owner, 0.05)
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
        guard let value = Self.attribute(owner, kAXFocusedWindowAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return }
        remember(value as! AXUIElement)
    }
    private func ranked(_ entries: [Entry]) -> [Entry] {
        let rankedEntries: [(index: Int, entry: Entry, rank: Int)] = entries.enumerated().map { index, entry in
            let rank = recent.firstIndex { CFEqual($0, entry.window) } ?? Int.max
            return (index, entry, rank)
        }
        return rankedEntries.sorted { a, b in
            a.rank == b.rank ? a.index < b.index : a.rank < b.rank
        }.map { $0.entry }
    }
    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }
    // Snapshot AppKit state on main; the worker only talks to Accessibility.
    private func startCollectionIfNeeded() {
        guard !collectionInFlight, let token = session, let front = requestedFront, entries.isEmpty else { return }
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == front else { cancel(); return }
        var appRanks: [pid_t: Int] = [:]
        for (rank, window) in recent.enumerated() {
            var pid: pid_t = 0
            if AXUIElementGetPid(window, &pid) == .success, appRanks[pid] == nil {
                appRanks[pid] = rank
            }
        }
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated
        }.map {
            AppSnapshot(app: $0, pid: $0.processIdentifier, name: $0.localizedName ?? "Window")
        }.sorted { a, b in
            if a.pid == front { return b.pid != front }
            if b.pid == front { return false }
            let ar = appRanks[a.pid] ?? Int.max, br = appRanks[b.pid] ?? Int.max
            return ar == br ? a.pid < b.pid : ar < br
        }
        collectionInFlight = true
        collectionQueue.async { [weak self] in
            let result = Self.collect(apps, front: front)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.collectionInFlight = false
                guard self.session == token else {
                    self.startCollectionIfNeeded()
                    return
                }
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == front else {
                    self.cancel()
                    return
                }
                if let focused = result.focused { self.remember(focused) }
                self.entries = self.ranked(result.entries.filter { !$0.app.isTerminated })
                guard !self.entries.isEmpty else { self.cancel(); return }
                let frontIndex = result.focused.flatMap { focused in
                    self.entries.firstIndex { CFEqual($0.window, focused) }
                }
                self.index = Self.selectionIndex(offset: self.offset, count: self.entries.count, frontIndex: frontIndex)
                if self.released { self.commit() } else { self.render() }
            }
        }
    }
    private static func collect(_ apps: [AppSnapshot], front: pid_t) -> (entries: [Entry], focused: AXUIElement?) {
        var result: [Entry] = []
        var frontWindow: AXUIElement?
        // A slow application must not monopolize the worker. This is a soft
        // budget; individual AX calls also have explicit messaging timeouts.
        let deadline = ProcessInfo.processInfo.systemUptime + 0.6
        for app in apps {
            guard ProcessInfo.processInfo.systemUptime < deadline else { break }
            let owner = AXUIElementCreateApplication(app.pid)
            AXUIElementSetMessagingTimeout(owner, 0.05)
            guard let windows = attribute(owner, kAXWindowsAttribute) as? [AXUIElement] else { continue }
            let focused = attribute(owner, kAXFocusedWindowAttribute)
            if app.pid == front, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() {
                frontWindow = (focused as! AXUIElement)
            }
            let ordered = windows.enumerated().sorted { a, b in
                guard let focused else { return a.offset < b.offset }
                let af = CFEqual(a.element, focused), bf = CFEqual(b.element, focused)
                return af == bf ? a.offset < b.offset : af
            }.map { $0.element }
            for window in ordered {
                if result.count >= 64 || ProcessInfo.processInfo.systemUptime >= deadline {
                    return (result, frontWindow)
                }
                AXUIElementSetMessagingTimeout(window, 0.05)
                guard (attribute(window, kAXRoleAttribute) as? String) == kAXWindowRole else { continue }
                let title = attribute(window, kAXTitleAttribute) as? String ?? ""
                result.append(Entry(app: app.app, window: window, title: title.isEmpty ? app.name : title))
            }
        }
        return (result, frontWindow)
    }
    static func selectionIndex(offset: Int, count: Int, frontIndex: Int?) -> Int {
        // When the focused window was omitted, first forward Tab selects the
        // first available window instead of silently skipping it.
        let base = frontIndex ?? (offset > 0 ? -1 : 0)
        return wrappedIndex(base + offset, count: count)
    }
    func removeTerminated(pid: pid_t) {
        recent.removeAll { window in
            var owner: pid_t = 0
            return AXUIElementGetPid(window, &owner) != .success || owner == pid
        }
    }
    static func wrappedIndex(_ offset: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let remainder = offset % count
        return remainder < 0 ? remainder + count : remainder
    }
    func step(reverse: Bool) {
        if released { cancel() }
        if session == nil {
            guard let front = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
            session = UUID()
            requestedFront = front
        }
        let delta = reverse ? -1 : 1
        if entries.isEmpty {
            offset += delta
            startCollectionIfNeeded()
            return
        }
        index = Self.wrappedIndex(index + delta, count: entries.count)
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
        guard hasSession, NSWorkspace.shared.frontmostApplication?.processIdentifier == requestedFront else {
            cancel()
            return
        }
        if entries.isEmpty {
            released = true
            return
        }
        guard entries.indices.contains(index) else { cancel(); return }
        let entry = entries[index]
        cancel()
        guard !entry.app.isTerminated else { return }
        AXUIElementSetMessagingTimeout(entry.window, 0.05)
        if Self.attribute(entry.window, kAXMinimizedAttribute) as? Bool == true {
            guard AXUIElementSetAttributeValue(entry.window, kAXMinimizedAttribute as CFString, kCFBooleanFalse) == .success else { return }
        }
        guard entry.app.activate(options: []) else { return }
        guard AXUIElementPerformAction(entry.window, kAXRaiseAction as CFString) == .success else { return }
        _ = AXUIElementSetAttributeValue(entry.window, kAXMainAttribute as CFString, kCFBooleanTrue)
        remember(entry.window)
    }
    func cancel() {
        session = nil
        requestedFront = nil
        released = false
        offset = 0
        panel?.orderOut(nil)
        entries.removeAll()
        // Keep only the small row views; release app icons and titles when hidden.
        for row in rows { row.icon.image = nil; row.label.stringValue = "" }
        rowPIDs = Array(repeating: nil, count: rows.count)
        index = 0
    }
}
