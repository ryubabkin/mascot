import Foundation

// Sample only the readings already made. A gap breaks continuity.
struct MacTrends {
    private var last = Date.distantPast
    private var floorCPU: Double?
    private var disk: (Double, Date)?
    private var started = [String: Date]()
    private(set) var evidence: String?
    private var report: String?
    mutating func sample(_ reading: MacState, now: Date) {
        let gap = now.timeIntervalSince(last)
        if gap >= 0 && gap < 15 { return }
        if gap > 45 || gap < 0 { self = MacTrends() }
        last = now
        var observed = Set<String>()
        if let busy = reading.busy {
            let previous = floorCPU ?? Double(min(60, busy))
            if busy >= 85 && Double(busy) >= previous + 20 { observed.insert("CPU at least 85 percent") }
            else { floorCPU = previous * 0.9 + Double(busy) * 0.1 }
        }
        if (reading.pressure ?? 0) >= 2 { observed.insert("memory pressure") }
        if reading.thermal >= 2 { observed.insert("serious heat") }
        if let free = reading.diskFree {
            if let (prior, time) = disk, now.timeIntervalSince(time) <= 3600, prior >= free + 5 {
                observed.insert("free space down at least 5 GB within an hour")
            } else if disk == nil || now.timeIntervalSince(disk!.1) > 3600 || free > disk!.0 { disk = (free, now) }
            if free < 5 { observed.insert("less than 5 GB free") }
        }
        started = started.filter { observed.contains($0.key) }
        for kind in observed where started[kind] == nil { started[kind] = now }
        let stable = started.filter { now.timeIntervalSince($0.value) >= 90 }.keys.sorted()
        let next = stable.isEmpty ? nil : "Measured for at least 90 seconds, cause unknown: " + stable.joined(separator: ", ")
        if evidence != next { report = next }
        evidence = next
    }
    mutating func take() -> String? { defer { report = nil }; return report }
}
