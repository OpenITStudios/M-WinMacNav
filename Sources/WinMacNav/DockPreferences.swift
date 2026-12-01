import Foundation

// Only own the explicitly listed keys. Never replace a preference domain.
enum DockPreferences {
    private static let domain = "com.apple.dock" as CFString
    private static let desired: [String: Any] = [
        "orientation": "bottom", "autohide": false, "magnification": false,
        "show-recents": false, "minimize-to-application": true, "mineffect": "scale"
    ]
    private static var backupURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/WinMacNav/dock-backup.plist")
    }
    private static func read(_ key: String) -> Any? {
        CFPreferencesCopyValue(key as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
    private static func write(_ key: String, _ value: Any?) {
        CFPreferencesSetValue(key as CFString, value as CFPropertyList?, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
    private static func sync() throws {
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else {
            throw NSError(domain: "WinMacNav.Dock", code: 1, userInfo: [NSLocalizedDescriptionKey: "Preference synchronization failed; backup retained."])
        }
    }
    private static func equal(_ a: Any?, _ b: Any?) -> Bool {
        if a == nil || b == nil { return a == nil && b == nil }
        return (a as? NSObject)?.isEqual(b) == true
    }
    static func plan() -> String {
        desired.keys.sorted().map { key in
            "\(key): \(read(key).map { String(describing: $0) } ?? "(unset)") → \(desired[key]!)"
        }.joined(separator: "\n")
    }
    static func apply() throws {
        let fm = FileManager.default
        // Existing backup means a previous apply is active or interrupted.
        guard !fm.fileExists(atPath: backupURL.path) else {
            throw NSError(domain: "WinMacNav.Dock", code: 2, userInfo: [NSLocalizedDescriptionKey: "Restore the existing backup before applying again."])
        }
        var snapshot: [String: [String: Any]] = [:]
        for (key, target) in desired {
            let old = read(key)
            if equal(old, target) { continue }
            var record: [String: Any] = ["present": old != nil, "applied": target]
            if let old { record["original"] = old }
            snapshot[key] = record
        }
        guard !snapshot.isEmpty else { return }
        try fm.createDirectory(at: backupURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: snapshot, format: .binary, options: 0)
        try data.write(to: backupURL, options: .withoutOverwriting)
        for (key, record) in snapshot { write(key, record["applied"]) }
        try sync()
    }
    static func restore() throws -> String {
        guard FileManager.default.fileExists(atPath: backupURL.path) else { return "No active backup." }
        let data = try Data(contentsOf: backupURL)
        guard let snapshot = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: [String: Any]],
              snapshot.allSatisfy({ key, record in
                  desired[key] != nil && equal(record["applied"], desired[key]) &&
                  record["present"] is Bool && ((record["present"] as? Bool == true) == (record["original"] != nil))
              }) else {
            throw NSError(domain: "WinMacNav.Dock", code: 3, userInfo: [NSLocalizedDescriptionKey: "Invalid backup; no settings changed."])
        }
        var conflicts: [String] = []
        for (key, record) in snapshot {
            let current = read(key)
            if equal(current, record["original"]) { continue }
            guard equal(current, record["applied"]) else { conflicts.append(key); continue }
            write(key, record["original"])
        }
        try sync()
        if conflicts.isEmpty {
            try FileManager.default.removeItem(at: backupURL)
            return "Original values restored. Changes may require logout."
        }
        return "Preserved user changes: " + conflicts.sorted().joined(separator: ", ") + ". Backup retained."
    }
}
