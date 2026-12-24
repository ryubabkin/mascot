// What the app knows about the stickers on the board, kept on this Mac:
// when each changed and since when it is in its state (for the conversation's facts, and the faded look of old resolved
// ones), what the user put off ("not now") and a quiet day. When and what to remind is its looks' own judgement, from the
// queue (Queue.swift); the app sets one morning briefing a day (Model+Briefing.swift).
import Foundation

struct NoteMemory: Codable, Equatable {
    var created: Date
    var changed: Date           // title, comment or date last changed
    var state: String
    var stateSince: Date
    var fingerprint: String
    var snoozedUntil: Date?
    var mentioned: Date?        // last time an answer named it
}

struct BoardMemory: Codable, Equatable {
    var memory: [String: NoteMemory] = [:]
    var quietDay = ""
    var morningDay = ""                 // the day the morning briefing came
    var morningOpened: String?          // the day its opening was given: not again that day, also after a restart in the middle
    var lastPresent: Date?              // the user last seen at the Mac (to five minutes), for when their day starts
    var dayStarted: String?             // the day the user's day started, when, and when they were last at the Mac before
    var dayStartedAt: Date?, awaySince: Date?

    static let fadeAfter = 7

    static func days(from: Date, to: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }
    static func dayKey(_ d: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // What changed on the board since it was last read.
    mutating func observe(_ cards: [BoardCard], now: Date) {
        var seen: [String: NoteMemory] = [:]
        for c in cards {
            let print = [c.title, c.comment, c.due].joined(separator: "\u{1}")
            var m = memory[c.id] ?? NoteMemory(created: now, changed: now, state: c.state, stateSince: now, fingerprint: print)
            if m.fingerprint != print { m.fingerprint = print; m.changed = now }
            if m.state != c.state { m.state = c.state; m.stateSince = now; m.changed = now; m.snoozedUntil = nil }
            seen[c.id] = m
        }
        memory = seen
    }
    func faded(_ card: BoardCard, now: Date) -> Bool {
        guard card.state == "resolved", let m = memory[card.id] else { return false }
        return Self.days(from: m.stateSince, to: now) >= Self.fadeAfter
    }
    func quiet(on now: Date) -> Bool { quietDay == Self.dayKey(now) }
    mutating func quiet(now: Date) { quietDay = Self.dayKey(now) }
    mutating func snooze(_ id: String, until: Date) { memory[id]?.snoozedUntil = until }

    // The plain facts about one sticker that a reminder is judged by: how long in its state, untouched, put off, named today.
    func facts(_ c: BoardCard, now: Date) -> String {
        guard let m = memory[c.id] else { return "" }
        var f: [String] = []
        let still = Self.days(from: m.stateSince, to: now), untouched = Self.days(from: max(m.changed, m.stateSince), to: now)
        if c.state == "resolved" { f.append("resolved \(still) days ago") }
        else if still >= 1 { f.append("\(c.state == "active" ? "in progress" : "new") for \(still) days") }
        if c.state != "resolved", untouched >= 2, untouched != still { f.append("untouched for \(untouched) days") }
        if let until = m.snoozedUntil, until > now { f.append("put off until \(Self.dayKey(until))") }
        if let said = m.mentioned, Calendar.current.isDate(said, inSameDayAs: now) { f.append("already mentioned today") }
        return f.joined(separator: ", ")
    }
}
