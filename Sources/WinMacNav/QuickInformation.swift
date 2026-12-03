import AppKit
import Darwin
import CPUTemperature

// One display, one timer, one bounded in-flight sample per metric; no history.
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

        var level: Level { level(previous: nil) }

        func level(previous: Level?) -> Level {
            let ratio = available / total
            if ratio < 0.10 || (previous == .critical && ratio < 0.12) { return .critical }
            if ratio < 0.20 || ((previous == .critical || previous == .warning) && ratio < 0.22) { return .warning }
            return .normal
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

    static func temperatureLevel(_ celsius: Double?, thermal: ProcessInfo.ThermalState, previous: Level? = nil) -> Level {
        if thermal == .critical { return .critical }
        if let celsius, celsius >= 90 || (previous == .critical && celsius >= 88) { return .critical }
        if thermal == .serious || thermal == .fair { return .warning }
        guard thermal == .nominal, let celsius else { return .unavailable }
        return celsius >= 75 || ((previous == .warning || previous == .critical) && celsius >= 73) ? .warning : .normal
    }

    private weak var button: NSStatusBarButton?
    private var timer: Timer?
    private let sensorWorker = DispatchQueue(label: "WinMacNav.temperature", qos: .utility, autoreleaseFrequency: .workItem)
    private let memoryWorker = DispatchQueue(label: "WinMacNav.memory", qos: .utility, autoreleaseFrequency: .workItem)
    private var temperaturePending: TimeInterval?
    private var memoryPending: TimeInterval?
    private var temperature: Double?
    private var thermal: ProcessInfo.ThermalState?
    private var memory: Memory?
    private var capacityLevel: Level?
    private var pressureSource: DispatchSourceMemoryPressure?
    private var pressure: Level = .normal
    private var suspended = false
    private var generation = 0
    private var mappingEnabled = false
    struct Indicator: Equatable {
        let level: Level
        let snapshot: String?

        // Preserve the last displayed number within a level. A change in data
        // availability must still be displayed, even if the color is unchanged.
        static func update(previous: Indicator?, level: Level, value: Double?,
                           format: (Double) -> String) -> Indicator {
            if let previous, previous.level == level,
               (previous.snapshot != nil) == (value != nil) {
                return previous
            }
            return Indicator(level: level, snapshot: value.map(format))
        }
    }
    private struct Display: Equatable {
        let temperature: Indicator
        let ram: Indicator
    }
    private var lastDisplay: Display?
    private var lastThermal: ProcessInfo.ThermalState?
    private var lastPressure: Level?
    private var lastMappingEnabled: Bool?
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
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 1
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            guard let self, let data = self.pressureSource?.data else { return }
            self.pressure = data.contains(.critical) ? .critical : data.contains(.warning) ? .warning : .normal
            self.render()
        }
        pressureSource = source
        source.resume()
        refresh()
    }

    func stop() {
        suspend()
        pressureSource?.cancel()
        pressureSource = nil
        button = nil
    }

    func suspend() {
        suspended = true
        generation += 1
        timer?.invalidate()
        timer = nil
        temperature = nil
        thermal = nil
        memory = nil
        capacityLevel = nil
        render()
    }

    func resume() {
        guard suspended, button != nil else { return }
        suspended = false
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.refresh() }
        timer.tolerance = 1
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        refresh()
    }

    func setMappingEnabled(_ enabled: Bool) {
        mappingEnabled = enabled
        render()
    }

    private func refresh() {
        guard !suspended, timer != nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let token = generation
        thermal = ProcessInfo.processInfo.thermalState
        if let pending = memoryPending {
            if now - pending >= 10 { memory = nil; capacityLevel = nil }
        } else {
            memoryPending = now
            memoryWorker.async { [weak self] in
                let result = Memory.read()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.memoryPending = nil
                    guard self.generation == token, !self.suspended else { return }
                    self.memory = result
                    self.capacityLevel = result?.level(previous: self.capacityLevel)
                    self.render()
                }
            }
        }
        if let pending = temperaturePending {
            if now - pending >= 10 { temperature = nil }
        } else {
            temperaturePending = now
            sensorWorker.async { [weak self] in
                let value = winmacnav_cpu_temperature()
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.temperaturePending = nil
                    guard self.generation == token, !self.suspended else { return }
                    self.temperature = value.isFinite ? value : nil
                    self.render()
                }
            }
        }
        render()
    }

    static func memoryLevel(_ capacity: Level?, pressure: Level) -> Level {
        if pressure == .critical { return .critical }
        guard let capacity else { return .unavailable }
        return pressure == .warning && capacity == .normal ? .warning : capacity
    }

    private func render() {
        guard let button else { return }
        let cpuLevel = thermal.map {
            Self.temperatureLevel(temperature, thermal: $0, previous: lastDisplay?.temperature.level)
        } ?? .unavailable
        let display = Display(
            temperature: Indicator.update(previous: lastDisplay?.temperature,
                                          level: cpuLevel, value: temperature) {
                String(format: "%.0f°C", $0)
            },
            ram: Indicator.update(previous: lastDisplay?.ram,
                                  level: Self.memoryLevel(capacityLevel, pressure: pressure),
                                  value: memory?.available) {
                String(format: "%.1f GB", $0 / 1e9)
            }
        )
        let changed = lastDisplay != display
        guard changed || lastThermal != thermal || lastPressure != pressure ||
              lastMappingEnabled != mappingEnabled else { return }
        let cpu = display.temperature.snapshot ?? "N/A"
        let ram = display.ram.snapshot ?? "N/A"
        if changed {
            let title = NSMutableAttributedString(string: "")
            func append(_ value: String, _ color: NSColor) {
                title.append(NSAttributedString(string: value, attributes: [.font: font, .foregroundColor: color]))
            }
            append(cpu, cpuLevel.color)
            append("  RAM ", .labelColor)
            append(ram, display.ram.level.color)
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
        lastThermal = thermal
        lastPressure = pressure
        lastMappingEnabled = mappingEnabled
        let detail = "Numbers are snapshots at each indicator's last level or availability change (not live readings). CPU: \(cpu) (hottest recognized sensor) | Thermal state: \(thermalName) | Estimated available RAM: \(ram) of \(capacity) | Memory pressure: \(pressure == .critical ? "Critical" : pressure == .warning ? "Warning" : "No warning observed") | Keyboard mapping: \(mappingEnabled ? "ON" : "OFF")"
        if button.toolTip != detail {
            button.toolTip = detail
            button.setAccessibilityLabel(detail)
        }
    }
}
