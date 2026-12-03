import AppKit
import Darwin
import CPUTemperature

// One display, one timer, one bounded in-flight sample; no history.
final class QuickInformation {
    enum Level: Int {
        case normal, warning, critical, unavailable

        var color: NSColor {
            switch self {
            case .normal: return .systemGreen
            case .warning: return .systemOrange
            case .critical: return .systemRed
            case .unavailable: return .secondaryLabelColor
            }
        }
    }

    struct Memory {
        let available: Double
        let total: Double

        // Estimate reusable physical memory from anonymous resident, wired
        // and compressed pages, subtracting purgeable pages. Not swap space.
        static func estimate(total: Double, pageSize: Double, anonymous: Double,
                             wired: Double, compressed: Double, purgeable: Double) -> Memory? {
            guard total > 0, pageSize > 0 else { return nil }
            let used = max(0, anonymous + wired + compressed - purgeable) * pageSize
            return Memory(available: max(0, min(total, total - used)), total: total)
        }

        var level: Level {
            let ratio = available / total
            return ratio < 0.10 ? .critical : ratio < 0.20 ? .warning : .normal
        }

        static func read() -> Memory? {
            let host = mach_host_self()
            defer { mach_port_deallocate(mach_task_self_, host) }
            var stats = vm_statistics64()
            var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
            let required = count
            let result = withUnsafeMutablePointer(to: &stats) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(required)) {
                    host_statistics64(host, HOST_VM_INFO64, $0, &count)
                }
            }
            guard result == KERN_SUCCESS, count >= required else { return nil }
            return estimate(total: Double(ProcessInfo.processInfo.physicalMemory),
                            pageSize: Double(vm_page_size),
                            anonymous: Double(stats.internal_page_count),
                            wired: Double(stats.wire_count),
                            compressed: Double(stats.compressor_page_count),
                            purgeable: Double(stats.purgeable_count))
        }
    }

    static func temperatureLevel(_ celsius: Double?, thermal: ProcessInfo.ThermalState) -> Level {
        if thermal == .critical { return .critical }
        if let celsius, celsius >= 90 { return .critical }
        if thermal == .serious || thermal == .fair { return .warning }
        guard thermal == .nominal, let celsius else { return .unavailable }
        return celsius >= 75 ? .warning : .normal
    }

    private struct Sample {
        let temperature: Double?
        let thermal: ProcessInfo.ThermalState
        let memory: Memory?

        static func read() -> Sample {
            let memory = Memory.read()
            let value = winmacnav_cpu_temperature()
            return Sample(temperature: value.isFinite ? value : nil,
                          thermal: ProcessInfo.processInfo.thermalState, memory: memory)
        }
    }

    private weak var button: NSStatusBarButton?
    private var timer: Timer?
    private let worker = DispatchQueue(label: "WinMacNav.quick-information", qos: .utility, autoreleaseFrequency: .workItem)
    private var pendingSince: TimeInterval?
    private var sample: Sample?
    private var mappingEnabled = false
    private struct Display: Equatable {
        let temperature: String
        let ram: String
        let temperatureLevel: Level
        let ramLevel: Level
    }
    private var lastDisplay: Display?
    private let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)

    func start(button: NSStatusBarButton?) {
        self.button = button
        guard timer == nil else { return }
        // One native template symbol, loaded once for the lifetime of the display.
        button?.image = NSImage(systemSymbolName: "thermometer", accessibilityDescription: "CPU temperature")
        button?.image?.isTemplate = true
        button?.imagePosition = .imageLeft
        lastDisplay = nil
        render()
        let timer = Timer(timeInterval: 10, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 2
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        refresh()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        button = nil
    }

    func setMappingEnabled(_ enabled: Bool) {
        mappingEnabled = enabled
        render()
    }

    private func refresh() {
        let now = ProcessInfo.processInfo.systemUptime
        if let pendingSince {
            // A stalled sensor must not create a backlog or show stale values.
            if now - pendingSince >= 20, sample != nil {
                sample = nil
                render()
            }
            return
        }
        pendingSince = now
        worker.async { [weak self] in
            let result = Sample.read()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pendingSince = nil
                guard self.timer != nil else { return }
                self.sample = result
                self.render()
            }
        }
    }

    private func render() {
        guard let button else { return }
        let thermal = sample?.thermal
        let temperature = sample?.temperature
        let memory = sample?.memory
        let cpu = temperature.map { String(format: "%.0f°C", $0) } ?? "N/A"
        let ram = memory.map { String(format: "%.1f GB", $0.available / 1e9) } ?? "N/A"
        let cpuLevel = thermal.map { Self.temperatureLevel(temperature, thermal: $0) } ?? .unavailable
        let display = Display(temperature: cpu, ram: ram, temperatureLevel: cpuLevel,
                              ramLevel: memory?.level ?? .unavailable)
        if lastDisplay != display {
            let title = NSMutableAttributedString(string: "")
            func append(_ value: String, _ color: NSColor) {
                title.append(NSAttributedString(string: value, attributes: [.font: font, .foregroundColor: color]))
            }
            append(cpu, cpuLevel.color)
            append("  RAM ", .labelColor)
            append(ram, display.ramLevel.color)
            button.attributedTitle = title
            lastDisplay = display
        }
        let thermalName: String
        switch thermal {
        case .some(.nominal): thermalName = "Nominal"
        case .some(.fair): thermalName = "Fair"
        case .some(.serious): thermalName = "Serious"
        case .some(.critical): thermalName = "Critical"
        default: thermalName = "Unavailable"
        }
        let capacity = memory.map { String(format: "%.1f GB", $0.total / 1e9) } ?? "N/A"
        let detail = "CPU: \(cpu) (hottest recognized sensor) | Thermal state: \(thermalName) | Estimated available RAM: \(ram) of \(capacity) | Keyboard mapping: \(mappingEnabled ? "ON" : "OFF")"
        if button.toolTip != detail {
            button.toolTip = detail
            button.setAccessibilityLabel(detail)
        }
    }
}
