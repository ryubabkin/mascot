// A short account of actual play and explicit choices. Never selects or ranks scenes for the body.
import Foundation

struct ActivityHistory: Codable, Equatable {
    struct Minute: Codable, Equatable {
        var at: Date
        var seconds: [String: Double] = [:]
    }
    struct Start: Codable, Equatable {
        var name: String
        var at: Date
    }
    private var minutes: [Minute] = []
    private var starts: [Start] = []
    private var selection: [String] = []
    private var selectedAt: Date?
    private var lastChoice: Date?
    private var choices = 0
    private var endedAt: Date?
    private var ending = ""

    private static let window: TimeInterval = 2 * 3600
    private static func recent(_ date: Date, _ now: Date) -> Bool {
        (0..<window).contains(now.timeIntervalSince(date))
    }

    mutating func chose(_ names: [String], now: Date) {
        let set = Set(names).sorted()
        if set != selection || lastChoice.map({ Self.recent($0, now) }) != true {
            choices = 0
            selectedAt = now
        }
        selection = set
        choices += 1
        lastChoice = now
    }

    mutating func started(_ name: String, now: Date) {
        starts = Array((starts + [Start(name: name, at: now)]).suffix(5))
    }

    mutating func ended(_ name: String, reason: String, now: Date) {
        ending = name + " " + reason
        endedAt = now
    }

    // Cut short and taken up again: the same start going on, so nothing stopped.
    mutating func resumed(_ name: String) {
        if ending == name + " interrupted" { ending = ""; endedAt = nil }
    }

    // Attribute each sense interval to its ending minute. Sleep gaps are excluded by senseBoredom.
    mutating func played(_ name: String, seconds: Double, now: Date) {
        guard seconds > 0 else { return }
        let minute = Date(timeIntervalSinceReferenceDate: floor(now.timeIntervalSinceReferenceDate / 60) * 60)
        if minutes.last?.at != minute {
            minutes.removeAll { !Self.recent($0.at, minute) }
            minutes.append(Minute(at: minute))
        }
        minutes[minutes.count - 1].seconds[name, default: 0] += seconds
    }

    func summary(for plan: [String]?, now: Date) -> String? {
        var parts: [String] = []
        if let plan, !plan.isEmpty, Set(plan) == Set(selection), choices > 1,
           let lastChoice, let selectedAt, Self.recent(lastChoice, now) {
            let elapsed = Int(lastChoice.timeIntervalSince(selectedAt) / 60)
            parts.append("same set chosen \(choices) times over \(elapsed > 0 ? "\(elapsed) min" : "less than a minute")")
        }
        var totals: [String: Double] = [:]
        for minute in minutes where Self.recent(minute.at, now) {
            for (name, seconds) in minute.seconds { totals[name, default: 0] += seconds }
        }
        let top = totals.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(4)
        if !top.isEmpty {
            parts.append("most played in last 2 h: " + top.map { name, seconds in
                name + (seconds < 60 ? " <1 min" : " \(Int(seconds / 60)) min")
            }.joined(separator: ", "))
        }
        let recent = starts.filter { Self.recent($0.at, now) }
        if !recent.isEmpty { parts.append("latest starts: " + recent.map(\.name).joined(separator: ", ")) }
        if let endedAt, Self.recent(endedAt, now) { parts.append("last stop: " + ending) }
        return parts.isEmpty ? nil : parts.joined(separator: "; ")
    }
}
