// The battery saver: on battery below half, or in macOS Low Power Mode, the mascot is drawn half as
// often and the keys, pointer and desktop are looked at half as often. Everything still works; the
// Mac is just woken less.
import Foundation
import IOKit.ps

enum Power {
    static let below = 50

    struct Reading: Equatable { var percent: Int?; var onBattery: Bool; var lowPowerMode: Bool }

    static func read() -> Reading {
        var reading = Reading(percent: nil, onBattery: false, lowPowerMode: ProcessInfo.processInfo.isLowPowerModeEnabled)
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return reading }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            if let now = d[kIOPSCurrentCapacityKey] as? Int, let most = d[kIOPSMaxCapacityKey] as? Int, most > 0 { reading.percent = now * 100 / most }
            reading.onBattery = d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
        }
        return reading
    }

    static func saving(_ r: Reading) -> Bool { r.lowPowerMode || (r.onBattery && (r.percent ?? 100) < below) }
}
