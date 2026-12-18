// Notifications: a meeting or reminder coming due, an answer that took a while, and something that
// still waits for the user. Titles from the calendar are only shown and spoken; Claude never sees them.
import Foundation

struct Meeting: Equatable, Sendable {
    let id: String; let title: String; let start: Date; let place: String
    var online = false      // a link as its place or its address
    var changed: Date? = nil, created: Date? = nil      // when it was last changed and made, for what is new in the calendar
    // For its look: only what kind of place, never the place or the title.
    var placeKind: String { online ? "online" : place.isEmpty ? "no place given" : "in a named place" }
}
struct DueReminder: Equatable, Sendable { let id: String; let title: String; let due: Date }
// How one meeting's announcement was taken: said this many minutes before its start, clicked this many seconds after it
// showed. Numbers only, for the look that chooses when to say the next one.
struct MeetingAct: Codable, Equatable { let before: Int; let clicked: Int }

struct Notice: Equatable, Identifiable {
    let id: String          // the item and its time, so a moved meeting is announced again
    let heading: String     // "In 5 minutes", "Reminder"
    let title: String
    let detail: String      // the time, and the place if there is one
    var starts: Date? = nil     // a meeting's start, so the heading is right when it is finally said
    var spokenAs: String? = nil     // said instead of the title, which then shows on the card only
    var app = ""                    // a companion card: the app its session runs in, brought forward on a click
    var urgent = false              // shown under a "!", not spoken

    func current(at now: Date) -> Notice {
        guard let starts else { return self }
        return Notice(id: id, heading: Notices.heading(starts: starts, now: now), title: title, detail: detail, starts: starts)
    }

    // Calendar titles can contain many English words inside a Ukrainian alert.
    func alertLanguage(ukrainian: Bool) -> Bool? {
        id.hasPrefix("meeting|") || id.hasPrefix("reminder|") || id.hasPrefix("plan|") ? ukrainian : nil
    }
    // The title is left out of the spoken line when the user doesn't want it read aloud.
    func spoken(titles: Bool) -> String { spokenAs ?? (titles ? "\(heading): \(title)." : "\(heading). " + Language.pick("Check the card.", "Перегляньте картку.")) }
}

enum Notices {
    static let lateMeeting = 300.0       // seconds after the start it is still worth saying (the Mac may have slept)
    static let lateReminder = 900.0
    // When a meeting is said is its look's choice (learned, not set). The borders: not
    // more than an hour before its start, and by its start; with no choice made (no look could be had), 5 minutes.
    static let meetingHorizon = 3600.0
    static let meetingLead = 300.0
    static func noticeId(_ m: Meeting) -> String { "meeting|\(m.id)|\(Int(m.start.timeIntervalSince1970))" }
    static let longTask = 20.0           // an answer that took this long is kept until it has been seen
    static let nudgeAfter = [60.0]                 // the one reminder, if the user stayed at the Mac
    static let settleAfter = 120.0                 // then settled, if still no answer
    static let cardLongest = 1800.0                // a card its looks left unreminded this long, with the user at the Mac, is reminded of

    static func minutes(_ n: Int) -> String {
        if !Language.isUkrainian { return n == 1 ? "1 minute" : "\(n) minutes" }
        let word = (11...14).contains(n % 100) ? "хвилин" : n % 10 == 1 ? "хвилину" : (2...4).contains(n % 10) ? "хвилини" : "хвилин"
        return "\(n) \(word)"
    }

    static func heading(starts: Date, now: Date) -> String {
        let left = Int((starts.timeIntervalSince(now) / 60).rounded(.up))
        return left >= 1 ? Language.pick("In \(minutes(left))", "Через \(minutes(left))") : Language.pick("Starting now", "Починається зараз")
    }

    private static func clock(_ date: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    // What has become due and hasn't been announced. "lead" is how long before a meeting to say so, unless "leads" has
    // the time its look chose for it (by its notice id); either within the borders.
    static func due(meetings: [Meeting], reminders: [DueReminder], now: Date, lead: Double, leads: [String: Double] = [:], seen: Set<String>) -> [Notice] {
        var found: [(Date, Notice)] = []
        for m in meetings {
            let before = min(meetingHorizon, max(0, leads[noticeId(m)] ?? lead))
            guard now >= m.start.addingTimeInterval(-before) && now < m.start.addingTimeInterval(lateMeeting) else { continue }
            found.append((m.start, Notice(id: noticeId(m), heading: heading(starts: m.start, now: now), title: m.title,
                                          detail: clock(m.start) + (m.place.isEmpty ? "" : " · " + m.place), starts: m.start)))
        }
        for r in reminders where now >= r.due && now < r.due.addingTimeInterval(lateReminder) {
            found.append((r.due, Notice(id: "reminder|\(r.id)|\(Int(r.due.timeIntervalSince1970))", heading: Language.pick("Reminder", "Нагадування"),
                                        title: r.title, detail: clock(r.due))))
        }
        return found.sorted { $0.0 < $1.0 }.map(\.1).filter { !seen.contains($0.id) }
    }
}
