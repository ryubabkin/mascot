import Foundation

struct ResourceBudget {
    private var recovery = Date.distantPast
    private var lastTrim = Date.distantPast
    private(set) var conserving = false
    mutating func update(_ sample: MacState, active: Bool, now: Date) -> Bool {
        let pressure = (sample.pressure ?? 1) >= 2
        if pressure || sample.lowPowerMode || sample.thermal >= 2 || (sample.onBattery && sample.warning > 0) {
            recovery = now + 60
        }
        conserving = recovery > now
        guard pressure, !active, now.timeIntervalSince(lastTrim) >= 300 else { return false }
        lastTrim = now
        return true
    }
}
