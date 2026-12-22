// Calendar and reminders (EventKit). The app does this itself so macOS asks *it* for permission.
// Every call has already passed the approval card where one is needed.
import AppKit
import EventKit

struct OpenReminder: Sendable { let title: String; let due: Date?; let wholeDay: Bool; let list: String }

@MainActor final class MacTools {
    private let store = EKEventStore()
    private var access = (false, false)

    // "2026-12-01T17:00" or "2026-12-01", in the Mac's time zone.
    static func parse(_ s: String) -> (date: Date, wholeDay: Bool)? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.isLenient = false
        for (format, wholeDay) in [("yyyy-MM-dd'T'HH:mm:ss", false), ("yyyy-MM-dd'T'HH:mm", false), ("yyyy-MM-dd HH:mm", false), ("yyyy-MM-dd", true)] {
            f.dateFormat = format
            if let d = f.date(from: s.trimmingCharacters(in: .whitespaces)) { return (d, wholeDay) }
        }
        return nil
    }

    nonisolated static func format(_ d: Date, wholeDay: Bool = false) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = wholeDay ? "EEE yyyy-MM-dd" : "EEE yyyy-MM-dd HH:mm"
        return f.string(from: d)
    }

    private func date(_ args: [String: Any], _ key: String) throws -> (date: Date, wholeDay: Bool) {
        guard let s = args[key] as? String, let d = Self.parse(s) else { throw Failure("\(key) must look like 2026-12-01T17:00 or 2026-12-01") }
        return d
    }

    // A call that needs no permission, so the argument checks can be tested without touching real data.
    static func range(_ from: (date: Date, wholeDay: Bool), _ to: (date: Date, wholeDay: Bool)) throws -> (Date, Date) {
        let end = to.wholeDay ? Calendar.current.date(byAdding: .day, value: 1, to: to.date)! : to.date
        guard end > from.date else { throw Failure("the end must come after the start") }
        guard end.timeIntervalSince(from.date) <= 32 * 86400 else { throw Failure("ask for at most 31 days at a time") }
        return (from.date, end)
    }

    private func allow(_ type: EKEntityType) async throws {
        let granted = type == .event ? try await store.requestFullAccessToEvents() : try await store.requestFullAccessToReminders()
        let name = type == .event ? "Calendars" : "Reminders"
        guard granted else { throw Failure("macOS access to \(name) is off: System Settings > Privacy & Security > \(name).") }
    }

    private func reminderList(_ name: String?) throws -> EKCalendar? {
        guard let name, !name.isEmpty else { return nil }
        guard let found = store.calendars(for: .reminder).first(where: { $0.title.caseInsensitiveCompare(name) == .orderedSame })
        else { throw Failure("there is no reminders list called \(name). Lists: " + store.calendars(for: .reminder).map(\.title).joined(separator: ", ")) }
        return found
    }

    // A busy span begins on the second concurrent event. Group triple bookings
    // into one span. Departures and arrivals at the same instant cancel out.
    static func conflicts(_ busy: [(Date, Date)], from: Date, to: Date) -> String {
        var changes: [Date: Int] = [:]
        for (start, end) in busy {
            let a = max(start, from), b = min(end, to)
            guard a < b else { continue }
            changes[a, default: 0] += 1
            changes[b, default: 0] -= 1
        }
        var active = 0, start = from, spans = 0, lines: [String] = []
        for t in changes.keys.sorted() {
            let next = active + changes[t, default: 0]
            if active < 2 && next >= 2 { start = t }
            if active >= 2 && next < 2 {
                spans += 1
                if spans <= 10 { lines.append("\(format(start)) to \(format(t))") }
            }
            active = next
        }
        if spans == 0 { return "No overlapping busy events in that period." }
        let rest = spans > lines.count ? " (first 10 shown, narrow the range for more)" : ""
        return "Overlapping busy periods: \(spans)\(rest)\n" + lines.joined(separator: "\n")
    }

    func perform(_ name: String, _ args: [String: Any]) async throws -> String {
        switch name {
        case "calendar_events":
            let (from, to) = try Self.range(try date(args, "from"), try date(args, "to"))
            try await allow(.event)
            let events = events(from, to).sorted { $0.startDate < $1.startDate }
            // Said with the answer, so that "nothing on" is not claimed for a calendar it was told not to read.
            let off = eventCalendars().filter { Self.calendarsOff.contains($0.id) }.count
            let left = off == 0 ? "" : "\n(Not included: \(off) calendar\(off == 1 ? "" : "s") the user turned off in this app's Settings, Connections.)"
            if args["conflictsOnly"] as? Bool == true {
                let busy = events.filter { $0.availability != .free && $0.status != .canceled }
                return Self.conflicts(busy.map { ($0.startDate, $0.endDate) }, from: from, to: to) + left
            }
            if events.isEmpty { return "No events in that period." + left }
            return events.prefix(60).map { e in
                let time = e.isAllDay ? Self.format(e.startDate, wholeDay: true) + " (all day)"
                    : Self.format(e.startDate) + " to " + Self.format(e.endDate)
                return "- \(time): \(e.title ?? "(no title)")" + (e.location.map { $0.isEmpty ? "" : " @ " + $0 } ?? "") + " [\(e.calendar.title)]"
            }.joined(separator: "\n") + left

        case "calendar_create_event":
            guard let title = args["title"] as? String, !title.isEmpty else { throw Failure("an event needs a title") }
            let start = try date(args, "start")
            let end = (args["end"] as? String).flatMap(Self.parse)?.date
                ?? (start.wholeDay ? start.date : start.date.addingTimeInterval(3600))
            guard end >= start.date else { throw Failure("the end must come after the start") }
            try await allow(.event)
            let event = EKEvent(eventStore: store)
            event.title = title; event.startDate = start.date; event.endDate = end; event.isAllDay = start.wholeDay
            event.notes = args["notes"] as? String; event.location = args["location"] as? String
            guard let calendar = store.defaultCalendarForNewEvents else { throw Failure("there is no default calendar") }
            event.calendar = calendar
            try store.save(event, span: .thisEvent)
            let made = event.calendarItemIdentifier; await MainActor.run { _ = Model.madeHere.insert(made) }      // the user's own word, not news for its looks
            return "Added \"\(title)\" on \(Self.format(start.date, wholeDay: start.wholeDay)) to the calendar \(calendar.title)." + (Self.calendarsOff.contains(calendar.calendarIdentifier) ? " That calendar is turned off in this app's Settings, so you won't see the event later." : "")

        case "reminders_list":
            try await allow(.reminder)
            let chosen = try reminderList(args["list"] as? String)
            let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: chosen.map { [$0] })
            // Turn them into plain values inside the callback: reminder objects must not cross threads.
            let items: [OpenReminder] = await withCheckedContinuation { done in
                _ = store.fetchReminders(matching: predicate) { found in
                    done.resume(returning: (found ?? []).map { r in
                        OpenReminder(title: r.title ?? "(no title)", due: r.dueDateComponents.flatMap { Calendar.current.date(from: $0) },
                                     wholeDay: r.dueDateComponents?.hour == nil, list: r.calendar.title)
                    }.sorted { ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture) })
                }
            }
            if items.isEmpty { return "No open reminders." }
            let lines = items.map { r in
                "- \(r.title)" + (r.due.map { " (due " + Self.format($0, wholeDay: r.wholeDay) + ")" } ?? "") + " [\(r.list)]"
            }
            return lines.prefix(60).joined(separator: "\n") + (lines.count > 60 ? "\n(\(lines.count - 60) more not shown)" : "")

        case "reminder_create":
            guard let title = args["title"] as? String, !title.isEmpty else { throw Failure("a reminder needs a title") }
            let due = args["due"] == nil ? nil : try date(args, "due")
            try await allow(.reminder)
            let reminder = EKReminder(eventStore: store)
            reminder.title = title; reminder.notes = args["notes"] as? String
            guard let calendar = try reminderList(args["list"] as? String) ?? store.defaultCalendarForNewReminders()
            else { throw Failure("there is no default reminders list") }
            reminder.calendar = calendar
            if let due {
                let parts: Set<Calendar.Component> = due.wholeDay ? [.year, .month, .day] : [.year, .month, .day, .hour, .minute]
                reminder.dueDateComponents = Calendar.current.dateComponents(parts, from: due.date)
                if !due.wholeDay { reminder.addAlarm(EKAlarm(absoluteDate: due.date)) }
            }
            try store.save(reminder, commit: true)
            return "Added the reminder \"\(title)\"" + (due.map { " due " + Self.format($0.date, wholeDay: $0.wholeDay) } ?? "") + " to \(calendar.title)."

        case "quit_app":         // the user approved the card; the helper checked it may be quit
            let pids = (args["pids"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.int32Value }, paths = args["paths"] as? [String] ?? []
            // Each process must still be the program the card named: an id the helper sends is checked, not trusted.
            guard pids.count == paths.count, zip(pids, paths).allSatisfy({ Self.path(of: $0) == $1 }) else { throw Failure("Those processes are no longer the ones approved, so nothing was quit.") }
            return try await Self.quit(name: args["name"] as? String ?? "", bundle: args["bundle"] as? String ?? "", pids: pids, force: args["force"] as? Bool == true)

        default:
            throw Failure("unknown tool \(name)")
        }
    }

    // For notifications. These never ask for access: without it they find nothing.
    static func hasAccess(_ type: EKEntityType) -> Bool { EKEventStore.authorizationStatus(for: type) == .fullAccess }

    func askForAccess() async {
        _ = try? await store.requestFullAccessToEvents()
        _ = try? await store.requestFullAccessToReminders()
    }

    // The calendar's events ahead for what is new in it, or nil without access (then nothing is known, not "none").
    // A shake only needs the end time. Never request permission or send event data.
    func activeMeetingEnd(at now: Date) -> Date? {
        guard Self.hasAccess(.event) else { return nil }
        freshen()
        return events(now, now.addingTimeInterval(1)).compactMap { event -> Date? in
            guard !event.isAllDay, event.status != .canceled, event.availability != .free,
                  event.startDate <= now, event.endDate > now,
                  !(event.attendees ?? []).contains(where: { $0.isCurrentUser && $0.participantStatus == .declined }) else { return nil }
            return event.endDate
        }.max()
    }
    func calendarAhead(from: Date, to: Date) async -> [Meeting]? { Self.hasAccess(.event) ? await comingUp(from: from, to: to).meetings : nil }
    func comingUp(from: Date, to: Date) async -> (meetings: [Meeting], reminders: [DueReminder]) {
        var meetings: [Meeting] = [], reminders: [DueReminder] = []
        freshen()
        if Self.hasAccess(.event) {
            meetings = events(from, to)
                .filter { e in !e.isAllDay && e.status != .canceled
                    && !(e.attendees ?? []).contains { $0.isCurrentUser && $0.participantStatus == .declined } }
                .map { Meeting(id: $0.calendarItemIdentifier, title: $0.title ?? "(no title)", start: $0.startDate, place: $0.location ?? "", online: $0.url != nil || ($0.location ?? "").contains("://"),
                                    changed: $0.lastModifiedDate ?? $0.creationDate, created: $0.creationDate) }
        }
        if Self.hasAccess(.reminder) {
            let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: to, calendars: nil)
            reminders = await withCheckedContinuation { done in
                _ = store.fetchReminders(matching: predicate) { found in
                    done.resume(returning: (found ?? []).compactMap { r in
                        guard let parts = r.dueDateComponents, parts.hour != nil, let due = Calendar.current.date(from: parts), due >= from else { return nil }
                        return DueReminder(id: r.calendarItemIdentifier, title: r.title ?? "(no title)", due: due)
                    })
                }
            }
        }
        return (meetings, reminders)
    }

    // Access given while running: the store reads afresh.
    private func freshen() {
        let granted = (Self.hasAccess(.event), Self.hasAccess(.reminder))
        if granted != access { access = granted; store.reset() }
    }
    // The calendars the user turned off in Settings, by id: their events are read for nothing but holidays, if also chosen there.
    static var calendarsOff: Set<String> { Model.calendarIds(UserDefaults.standard.string(forKey: "calendarsOff") ?? "") }
    // Which to read: nil is all of them; an empty list is none (macOS itself takes an empty list for all).
    static func readable(_ all: [String], off: Set<String>) -> [String]? { off.isDisjoint(with: all) ? nil : all.filter { !off.contains($0) } }
    private func events(_ from: Date, _ to: Date) -> [EKEvent] {
        let all = store.calendars(for: .event), ids = Self.readable(all.map(\.calendarIdentifier), off: Self.calendarsOff)
        if ids?.isEmpty == true { return [] }
        let read = ids.map { ids in all.filter { ids.contains($0.calendarIdentifier) } }
        return store.events(matching: store.predicateForEvents(withStart: from, end: to, calendars: read))
    }
    // Every calendar of events macOS has, for the holiday picker in Settings: its id, name and account.
    #if SELFTEST
    nonisolated(unsafe) static var testCalendars: [(id: String, title: String, account: String)]?
    #endif
    func eventCalendars() -> [(id: String, title: String, account: String)] {
        #if SELFTEST
        if let test = Self.testCalendars { return test }
        #endif
        freshen()
        guard Self.hasAccess(.event) else { return [] }
        return store.calendars(for: .event).map { ($0.calendarIdentifier, $0.title, $0.source?.title ?? "") }
            .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }
    // A day's holidays: the all-day events of the calendars the user ticked as holiday calendars, by
    // name only, at most three, each cut to 60 characters. Their names go to Claude at its looks; nothing else of the calendar.
    // Nil with no access to the calendars (tried again later).
    func holidays(on day: Date, calendars ids: Set<String>) -> [String]? {
        guard !ids.isEmpty else { return [] }
        freshen()
        guard Self.hasAccess(.event) else { return nil }
        let chosen = store.calendars(for: .event).filter { ids.contains($0.calendarIdentifier) }
        let start = Calendar.current.startOfDay(for: day)
        guard !chosen.isEmpty, let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return [] }
        return Self.holidayNames(store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: chosen)).map { ($0.title ?? "", $0.isAllDay) })
    }
    // How many open reminders are due before a time, overdue and whole-day ones included (the morning briefing): a count only.
    func remindersDue(before end: Date) async -> Int? {
        freshen()
        guard Self.hasAccess(.reminder) else { return nil }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: end, calendars: nil)
        return await withCheckedContinuation { done in
            _ = store.fetchReminders(matching: predicate) { found in
                done.resume(returning: (found ?? []).filter { r in r.dueDateComponents.flatMap { Calendar.current.date(from: $0) }.map { $0 < end } ?? false }.count)
            }
        }
    }
    // How many birthdays macOS's Birthdays calendar has on a day (the morning briefing): a count, never names.
    func birthdays(on day: Date) -> Int? {
        freshen()
        guard Self.hasAccess(.event) else { return nil }
        let start = Calendar.current.startOfDay(for: day), calendars = store.calendars(for: .event).filter { $0.type == .birthday && !Self.calendarsOff.contains($0.calendarIdentifier) }
        guard !calendars.isEmpty, let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return 0 }
        return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: calendars)).count
    }
    static func holidayNames(_ events: [(title: String, allDay: Bool)]) -> [String] {
        var names: [String] = []
        for e in events where e.allDay {
            let name = String(e.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
            if !name.isEmpty, !names.contains(name) { names.append(name) }
        }
        return Array(names.prefix(3))
    }

    // The program a process runs, as macOS reports it.
    static func path(of pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? String(decoding: buffer.prefix(Int(length)).map { UInt8(bitPattern: $0) }, as: UTF8.self) : nil
    }

    // An app is asked to quit as with Cmd-Q (or forced); a lone process gets SIGTERM (or SIGKILL).
    // Never the assistant itself. Waits a few seconds to say whether it went.
    static func quit(name: String, bundle: String, pids: [Int32], force: Bool) async throws -> String {
        let me = ProcessInfo.processInfo.processIdentifier
        let apps = bundle.isEmpty ? [] : NSWorkspace.shared.runningApplications.filter { $0.bundleURL?.path == bundle && $0.processIdentifier != me }
        let gone: () -> Bool
        if !apps.isEmpty {
            for app in apps { _ = force ? app.forceTerminate() : app.terminate() }
            gone = { apps.allSatisfy(\.isTerminated) }
        } else {
            let targets = pids.filter { $0 > 1 && $0 != me }
            guard !targets.isEmpty else { throw Failure("\(name) isn't running.") }
            for pid in targets where kill(pid, force ? SIGKILL : SIGTERM) != 0 && errno != ESRCH {
                throw Failure("macOS didn't let me stop \(name) (\(String(cString: strerror(errno)))).")
            }
            gone = { targets.allSatisfy { kill($0, 0) != 0 && errno == ESRCH } }
        }
        for _ in 0..<12 where !gone() { try? await Task.sleep(for: .milliseconds(500)) }
        if gone() { return "\(name) has \(force ? "been force quit" : "quit")." }
        return force ? "\(name) is still running after a force quit." : "\(name) was asked to quit and is still open: it may be asking to save something. Force quitting would lose unsaved work."
    }
}
