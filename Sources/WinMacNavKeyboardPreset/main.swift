import AppKit
import IOKit.hid

func run(_ path: String, _ arguments: [String]) throws -> Data {
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = arguments
    process.standardOutput = output
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw CocoaError(.executableLoad, userInfo: [NSFilePathErrorKey: path])
    }
    return data
}

let mapping: [[String: UInt64]] = [
    (0x7000000E3, 0x7000000E0),
    (0x7000000E0, 0x7000000E3),
    (0x7000000E4, 0x7000000E7),
    (0x7000000E7, 0x7000000E4),
].map { source, destination in
    ["HIDKeyboardModifierMappingSrc": source, "HIDKeyboardModifierMappingDst": destination]
}
let preset = mapping as CFArray
let domain = kCFPreferencesAnyApplication
let user = kCFPreferencesCurrentUser
let host = kCFPreferencesCurrentHost

final class KeyboardPresetAgent {
    private var updates: Timer?
    private var fallbackScan: Timer?
    // Refresh once at login and retry if macOS could not apply saved changes.
    private var needsRefresh = true

    func keyboardAttached() {
        updates?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: false) { [weak self] _ in
            self?.applyToConnectedKeyboards()
        }
        updates = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func applyToConnectedKeyboards() {
        do {
            let devices = try run("/usr/bin/hidutil", ["list", "--matching", #"{"PrimaryUsagePage":1,"PrimaryUsage":6}"#])
            let rows = String(decoding: devices, as: UTF8.self).split(separator: "\n")
            var preferenceKeys = Set<String>()
            for row in rows {
                let fields = row.split(whereSeparator: \.isWhitespace)
                guard fields.count >= 2, fields[0].hasPrefix("0x"), fields[1].hasPrefix("0x"),
                      let vendor = UInt32(fields[0].dropFirst(2), radix: 16),
                      let product = UInt32(fields[1].dropFirst(2), radix: 16) else { continue }
                preferenceKeys.insert("com.apple.keyboard.modifiermapping.\(vendor)-\(product)-0")
            }

            guard CFPreferencesSynchronize(domain, user, host) else { return }
            for key in preferenceKeys {
                let key = key as CFString
                if let existing = CFPreferencesCopyValue(key, domain, user, host), CFEqual(existing, preset) { continue }
                CFPreferencesSetValue(key, preset, domain, user, host)
                needsRefresh = true
            }
            if needsRefresh, CFPreferencesSynchronize(domain, user, host) {
                _ = try run("/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings", ["-u"])
                needsRefresh = false
            }
        } catch {
            NSLog("WinMacNav could not apply the keyboard preset: %@", error.localizedDescription)
        }
    }

    func monitor() {
        // Retain the existing fallback for missed device notifications.
        // The main app owns event-tap recovery; never restart it from here.
        let timer = Timer(timeInterval: 120, repeats: true) { [weak self] _ in
            self?.applyToConnectedKeyboards()
        }
        timer.tolerance = 15
        fallbackScan = timer
        RunLoop.main.add(timer, forMode: .common)
    }
}

let agent = KeyboardPresetAgent()
let keyboardManager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(keyboardManager, [kIOHIDDeviceUsagePageKey: 1, kIOHIDDeviceUsageKey: 6] as CFDictionary)
IOHIDManagerRegisterDeviceMatchingCallback(keyboardManager, { context, _, _, _ in
    guard let context else { return }
    Unmanaged<KeyboardPresetAgent>.fromOpaque(context).takeUnretainedValue().keyboardAttached()
}, Unmanaged.passUnretained(agent).toOpaque())
IOHIDManagerScheduleWithRunLoop(keyboardManager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
agent.keyboardAttached()
agent.monitor()
withExtendedLifetime(keyboardManager) { CFRunLoopRun() }
