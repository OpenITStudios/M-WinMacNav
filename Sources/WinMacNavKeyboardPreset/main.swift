import AppKit
import ApplicationServices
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
    private var healthCheck: Timer?
    private var missingTapPID: pid_t?
    private var lastRestart: TimeInterval = -.infinity
    // Refresh once at login and retry if macOS could not apply saved changes.
    private var needsRefresh = true
    private var lastKeyboardScan: TimeInterval = -.infinity

    func keyboardAttached() {
        updates?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: false) { [weak self] _ in
            self?.applyToConnectedKeyboards()
        }
        updates = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func applyToConnectedKeyboards() {
        lastKeyboardScan = ProcessInfo.processInfo.systemUptime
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
        let timer = Timer(timeInterval: 20, repeats: true) { [weak self] _ in
            self?.checkEventTap()
        }
        timer.tolerance = 5
        healthCheck = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func checkEventTap() {
        let now = ProcessInfo.processInfo.systemUptime
        if needsRefresh || now - lastKeyboardScan >= 120 { applyToConnectedKeyboards() }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "com.openitstudios.winmacnav")
        guard let pid = apps.first(where: { $0.bundleURL?.path == "/Applications/WinMacNav.app" })?.processIdentifier else {
            missingTapPID = nil
            return
        }

        var count: UInt32 = 0
        var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: 256)
        guard CGGetEventTapList(UInt32(taps.count), &taps, &count) == .success,
              count < taps.count else { return }
        let listensForKeyDown = CGEventMask(1) << CGEventType.keyDown.rawValue
        if taps.prefix(Int(count)).contains(where: { $0.tappingProcess == pid && $0.enabled && $0.eventsOfInterest & listensForKeyDown != 0 }) {
            missingTapPID = nil
            return
        }

        let previousPID = missingTapPID
        missingTapPID = pid
        // A repeat miss confirms the tap is gone. A cooldown limits retries
        // when macOS permissions prevent the app from creating a replacement.
        guard previousPID == pid, now - lastRestart >= 300 else { return }
        lastRestart = now
        missingTapPID = nil
        do {
            _ = try run("/bin/launchctl", ["kickstart", "-k", "gui/\(getuid())/com.openitstudios.winmacnav.autostart"])
        } catch {
            NSLog("WinMacNav could not restart: %@", error.localizedDescription)
        }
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
