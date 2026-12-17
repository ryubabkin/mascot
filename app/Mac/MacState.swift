// The Mac's own state: read in the app's process through public APIs, with no other program and no
// permission (checked). Numbers only: what they mean is the decider's
// judgement, never a conclusion here.
import Foundation
import IOKit.ps

struct MacState: Equatable {
    var thermal = 0                         // ProcessInfo's thermal state: 0 nominal, 1 fair, 2 serious, 3 critical
    var lowPowerMode = false
    var memoryUsed: Double?                 // GB, as Activity Monitor counts it: app memory, wired, compressed; nil: unread
    var memoryTotal = 0.0
    var pressure: Int?                      // the kernel's memory pressure: 1 normal, 2 warning, 4 critical
    var swap: Double?                       // GB
    var load = 0.0, cores = 1               // the load average over a minute, and the processor's cores
    var busy: Int?                          // percent of the processor busy since the reading before
    var diskFree: Double?, diskTotal: Double?
    var battery: Int?                       // percent; nil on a Mac with no battery
    var onBattery = false, charging = false
    var warning = 0                         // macOS's own battery warning: 0 none, 1 early, 2 final

    static let gib = 1_073_741_824.0

    // The battery in words, without "%" (the helper keeps letters, digits and a few marks only). This much goes with
    // a request too; macOS's own warning goes to the deciders only (warningText).
    var batteryText: String {
        guard let battery else { return "no battery" }
        return "\(battery) percent, \(onBattery ? "on battery" : charging ? "on the charger, charging" : "on the charger")"
    }
    var warningText: String { ["", ", macOS warns the battery is low", ", macOS warns the battery is about to run out"][min(2, max(0, warning))] }

    // The rest in one line, for the deciders (never with a request). A reading that failed is left out.
    var line: String {
        func gb(_ x: Double) -> String { x >= 100 ? String(Int(x.rounded())) : String(format: "%.1f", x) }
        var parts: [String] = []
        if let used = memoryUsed { parts.append("memory \(gb(used)) of \(gb(memoryTotal)) GB used" + (pressure.map { ", pressure \([1: "normal", 2: "warning", 4: "critical"][$0] ?? "level \($0)")" } ?? "") + (swap.map { ", swap \(gb($0)) GB" } ?? "")) }
        parts.append("processor " + (busy.map { "\($0) percent busy, " } ?? "") + "load \(String(format: "%.1f", load)) on \(cores) cores")
        if let free = diskFree, let total = diskTotal { parts.append("disk \(gb(free)) of \(gb(total)) GB free") }
        parts.append("heat \(["nominal", "fair", "serious", "critical"][min(3, max(0, thermal))])")
        parts.append("low power mode \(lowPowerMode ? "on" : "off")")
        return parts.joined(separator: "; ")
    }
}

// Reads the state. The processor's use needs two readings, so the reader keeps the last one. Free disk can take a
// while (macOS may work out what it could purge), so it is read at most once a minute, on another thread: a reading
// shows the last one found.
final class MacReader: @unchecked Sendable {
    static let shared = MacReader()
    static let diskEvery = 60.0
    private static let host = mach_host_self()      // once: each call adds a reference to the port
    private let lock = NSLock()
    private var ticks: [UInt64] = [], disk: (free: Double, total: Double)?, diskAsked = Date.distantPast

    func read(now: Date = Date()) -> MacState {
        let p = ProcessInfo.processInfo
        var s = MacState(thermal: p.thermalState.rawValue, lowPowerMode: p.isLowPowerModeEnabled, memoryTotal: Double(p.physicalMemory) / MacState.gib, cores: p.activeProcessorCount)
        memory(&s)
        var l = [Double](repeating: 0, count: 3)
        if getloadavg(&l, 3) > 0 { s.load = l[0] }
        lock.lock(); defer { lock.unlock() }
        let now2 = Self.ticks()
        if now2.count == 4, ticks.count == 4 {
            let d = (0..<4).map { Double(now2[$0] &- ticks[$0]) }, busy = d[0] + d[1] + d[3], all = busy + d[2]
            if all > 0 { s.busy = Int((busy / all * 100).rounded()) }
        }
        ticks = now2
        if abs(now.timeIntervalSince(diskAsked)) >= Self.diskEvery {
            diskAsked = now
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let found = Self.disk(), let self else { return }
                self.lock.lock(); self.disk = found; self.lock.unlock()
            }
        }
        if let disk { s.diskFree = disk.free; s.diskTotal = disk.total }
        Self.power(&s)
        return s
    }

    private func memory(_ s: inout MacState) {
        var v = vm_statistics64(); var n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &v) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(Self.host, HOST_VM_INFO64, $0, &n) } }
        if r == KERN_SUCCESS {
            let pages = Double(v.internal_page_count) - Double(v.purgeable_count) + Double(v.wire_count) + Double(v.compressor_page_count)
            s.memoryUsed = max(0, pages) * Double(vm_kernel_page_size) / MacState.gib
        }
        var level: Int32 = 0, size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0, level > 0 { s.pressure = Int(level) }
        var swap = xsw_usage(), swapSize = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 { s.swap = Double(swap.xsu_used) / MacState.gib }
    }

    // The processor's ticks, all cores added: user, system, idle, nice.
    private static func ticks() -> [UInt64] {
        var info: processor_info_array_t?, count = mach_msg_type_number_t(0), cpus = natural_t(0)
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cpus, &info, &count) == KERN_SUCCESS, let info else { return [] }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(count) * vm_size_t(MemoryLayout<integer_t>.stride)) }
        var t = [UInt64](repeating: 0, count: 4)
        for c in 0..<Int(cpus) { for k in 0..<4 { t[k] += UInt64(UInt32(bitPattern: info[c * Int(CPU_STATE_MAX) + k])) } }
        return t
    }

    private static func disk() -> (free: Double, total: Double)? {
        let root = URL(fileURLWithPath: "/")
        let capacity = try? root.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey])
        guard let total = capacity?.volumeTotalCapacity, total > 0 else { return nil }
        let important = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        let usual = capacity?.volumeAvailableCapacity.map(Int64.init)
        let estimate = important?.volumeAvailableCapacityForImportantUsage
        guard let free = estimate.flatMap({ $0 > 0 ? $0 : nil }) ?? usual, free >= 0 else { return nil }
        return (Double(free) / MacState.gib, Double(total) / MacState.gib)
    }

    static func power(_ s: inout MacState) {
        let level = IOPSGetBatteryWarningLevel()
        s.warning = level == kIOPSLowBatteryWarningFinal ? 2 : level == kIOPSLowBatteryWarningEarly ? 1 : 0
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            if let now = d[kIOPSCurrentCapacityKey] as? Int, let most = d[kIOPSMaxCapacityKey] as? Int, most > 0 { s.battery = now * 100 / most }
            s.onBattery = d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
            s.charging = d[kIOPSIsChargingKey] as? Bool ?? false
        }
    }
}

// What a change is measured against: the readings macOS itself reports changes of.
struct AroundMarks: Equatable {
    var hasBattery: Bool, onBattery: Bool, warning: Int, thermal: Int, pressure: Int?, lowPower: Bool
    init(_ m: MacState) { hasBattery = m.battery != nil; onBattery = m.onBattery; warning = m.warning; thermal = m.thermal; pressure = m.pressure; lowPower = m.lowPowerMode }

    static let heat = ["nominal", "fair", "serious", "critical"], memory = [1: "normal", 2: "warning", 4: "critical"]
    func changes(to new: AroundMarks) -> [AroundChange] {
        var c: [AroundChange] = []
        let h = { Self.heat[min(3, max(0, $0))] }, m = { Self.memory[$0] ?? "level \($0)" }
        if hasBattery && new.hasBattery && onBattery != new.onBattery { c.append(.init("charger", new.onBattery ? "the charger was unplugged" : "the charger was plugged in")) }
        if new.warning > warning { c.append(.init("battery warning", new.warning >= 2 ? "macOS warns the battery is about to run out" : "macOS warns the battery is low")) }
        if new.thermal != thermal { c.append(.init("heat", "the Mac's heat went from \(h(thermal)) to \(h(new.thermal))")) }
        if let was = pressure, let now = new.pressure, was != now { c.append(.init("memory", "memory pressure went from \(m(was)) to \(m(now))")) }
        if new.lowPower != lowPower { c.append(.init("low power mode", "low power mode was switched \(new.lowPower ? "on" : "off")")) }
        return c
    }
}

// One change: its kind (what the helper is told) and the words.
struct AroundChange: Equatable {
    var kind: String, text: String
    var counted = false      // already counted for the user's rhythm, while it waited for a look
    var wakes = false        // wakes a look whatever the last one chose to skip
    init(_ kind: String, _ text: String) { self.kind = kind; self.text = text }
}
