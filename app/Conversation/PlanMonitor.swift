import Foundation

// One reading per minute at most. A missed tick never creates a queue.
struct PlanMonitor {
    private let storage: UserDefaults
    init(storage: UserDefaults = .standard) { self.storage = storage }
    private var request: String?
    private var next = Date.distantPast
    private var retry: TimeInterval = 60
    // Control replies can briefly go backwards. Preserve the lowest remaining
    // amount observed for this account and window while a warning is held.
    private var lowest: (scope: String, reset: Date, left: Double)?
    private var reading: (scope: String, reset: Date, left: Double, at: Date)?
    var pending: Bool { reading != nil }

    mutating func poll(_ now: Date) -> String? {
        guard now >= next else { return nil }
        reading = nil
        request = UUID().uuidString
        next = now.addingTimeInterval(60)
        return request
    }

    mutating func receive(_ message: [String: Any], now: Date) {
        guard let request, message["id"] as? String == request, now < next else { return }
        self.request = nil
        guard let scope = message["scope"] as? String, !scope.isEmpty,
              let seconds = message["reset"] as? Double, seconds.isFinite, seconds > now.timeIntervalSince1970,
              seconds <= now.timeIntervalSince1970 + 6 * 3600,
              let used = message["used"] as? Double, (0...100).contains(used) else {
            retry = min(600, retry * 2)
            next = now.addingTimeInterval(retry)
            return
        }
        retry = 60
        let reset = Date(timeIntervalSince1970: seconds)
        let left = 100 - used
        if lowest?.scope != scope || lowest?.reset != reset || left < (lowest?.left ?? 101) {
            lowest = (scope, reset, left)
        }
        if let low = lowest, low.left <= 50 { reading = (scope, reset, low.left, now) }
    }

    // Only consume a crossing when the card can be shown.
    mutating func take(_ now: Date) -> Notice? {
        defer { reading = nil }
        guard let r = reading, now >= r.at, now < next, now < r.reset,
              let threshold = [5,25,50].first(where: { r.left <= Double($0) }) else { return nil }
        let key = "planWarnings"
        let window = "\(r.scope)|\(Int(r.reset.timeIntervalSince1970))"
        var delivered = (storage.dictionary(forKey: key) as? [String: Int] ?? [:]).filter {
            (Double($0.key.split(separator: "|").last ?? "") ?? 0) > now.timeIntervalSince1970
        }
        guard threshold < (delivered[window] ?? 100) else { return nil }
        delivered[window] = threshold
        storage.set(delivered, forKey: key)
        let time = DateFormatter.localizedString(from: r.reset, dateStyle: .none, timeStyle: .short)
        let left = r.left.formatted(.number.precision(.fractionLength(0...1)))
        let line = Language.pick("\(left)% remaining on your five-hour Claude limit at the lowest reading. Resets at \(time).",
                                 "Найменший зафіксований залишок — \(left)% п’ятигодинного ліміту Claude. Оновиться о \(time).")
        return Notice(id: "plan|\(threshold)", heading: Language.pick("Claude usage", "Ліміт Claude"), title: line, detail: "")
    }
}
