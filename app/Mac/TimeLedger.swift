import Foundation
import Combine

struct TimeLedger: Codable {
    struct Day: Codable {
        var date: Date, workspace: Int
        var active = 0.0, focused = 0.0, calendar = 0.0, longest = 0.0
        var start: Date?
        var applications: [String: Double]?
    }
    private(set) var days = [Day]()
    private var previous: Date?
    private var app: String?
    private var streak = 0.0
    enum CodingKeys: CodingKey { case days }

    mutating func interrupt() { previous = nil; streak = 0; app = nil }
    mutating func prune(now: Date, retention: Int) {
        let calendar = Calendar.current
        guard let oldest = calendar.date(byAdding: .day, value: 1 - max(1, retention), to: calendar.startOfDay(for: now)) else { return }
        days.removeAll { $0.date < oldest || $0.date > now }
    }
    mutating func sample(now: Date, workspace: Int, available: Bool, focusing: Bool, meeting: Bool, bundle: String) {
        guard available else { interrupt(); return }
        if app != bundle { interrupt(); app = bundle }
        let last = previous
        previous = now
        guard let last, now > last, now.timeIntervalSince(last) <= 35, Calendar.current.isDate(now, inSameDayAs: last) else { streak = 0; return }
        let day = Calendar.current.startOfDay(for: now)
        if !days.contains(where: { $0.date == day && $0.workspace == workspace }) {
            days.append(Day(date: day, workspace: workspace))
        }
        guard let index = days.lastIndex(where: { $0.date == day && $0.workspace == workspace }) else { return }
        let seconds = now.timeIntervalSince(last)
        days[index].active += seconds
        if days[index].applications == nil { days[index].applications = [:] }
        days[index].applications?[bundle, default: 0] += seconds
        if meeting { days[index].calendar += seconds; streak = 0; return }
        if focusing { days[index].focused += seconds }
        streak += seconds
        if streak > days[index].longest {
            days[index].longest = streak
            days[index].start = now - streak
        }
    }
    mutating func exclude(_ blocked: (String) -> Bool) {
        for i in days.indices { days[i].applications = days[i].applications?.filter { !blocked($0.key) } }
    }
    func report(_ workspace: Int) -> [String] {
        days.filter { $0.workspace == workspace }.sorted { $0.date > $1.date }.map { day in
            let time = day.start?.formatted(date: .omitted, time: .shortened) ?? "—"
            return "\(day.date.formatted(date: .abbreviated, time: .omitted)) · active \(Int(day.active/60)) min · focus timer \(Int(day.focused/60)) · calendar busy \(Int(day.calendar/60)) · longest single-app interval \(Int(day.longest/60)) min at \(time)"
        }
    }
}

@MainActor final class TimeBook: ObservableObject {
    static let shared = TimeBook()
    let defaults: UserDefaults
    @Published private(set) var ledger: TimeLedger
    @Published var enabled: Bool { didSet { defaults.set(enabled, forKey:"timeOptIn"); boundary() } }
    @Published var paused = false { didSet { boundary() } }
    @Published var calendar: Bool { didSet { defaults.set(calendar, forKey:"timeCalendar"); boundary() } }
    @Published var workspace: Int { didSet { defaults.set(workspace, forKey:"timeSpace"); boundary() } }
    @Published var retention: Int { didSet { defaults.set(retention, forKey:"timeDays"); flush(Date()) } }
    private var next = Date.distantPast, saveAt = Date.distantPast, checkMeeting = Date.distantPast
    private var busyUntil: Date?
    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        enabled = defaults.bool(forKey:"timeOptIn")
        calendar = defaults.bool(forKey:"timeCalendar")
        workspace = defaults.integer(forKey:"timeSpace")
        retention = min(14, max(1, defaults.object(forKey:"timeDays") as? Int ?? 7))
        ledger = (try? JSONDecoder().decode(TimeLedger.self, from: defaults.data(forKey:"timeTotals") ?? Data())) ?? TimeLedger()
        flush(Date())
    }
    func ledgerBoundary() { ledger.interrupt(); next = .distantPast }
    func boundary() {
        ledger.interrupt()
        checkMeeting = .distantPast; busyUntil = nil
        flush(Date())
    }
    func exclude(_ blocked: (String) -> Bool) { ledger.exclude(blocked); boundary() }
    func clear() { ledger = TimeLedger(); boundary() }
    func flush(_ date: Date) {
        ledger.prune(now: date, retention: retention)
        if ledger.days.isEmpty { defaults.removeObject(forKey:"timeTotals") }
        else { defaults.set(try? JSONEncoder().encode(ledger), forKey:"timeTotals") }
        saveAt = date + 60
    }
    func tick(now: Date, application: () -> String?, focus: Bool, busy: () -> Date?) {
        guard now >= next else { return }
        next = now + 15
        if now >= saveAt && !ledger.days.isEmpty { flush(now) }
        guard enabled, !paused else { return }
        guard let bundle = application(), !bundle.isEmpty else { ledger.interrupt(); return }
        if calendar && now >= checkMeeting { busyUntil = busy(); checkMeeting = now + 60 }
        ledger.sample(now: now, workspace: workspace, available: true, focusing: focus, meeting: (busyUntil ?? .distantPast) > now, bundle: bundle)
    }
}
