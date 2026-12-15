import Foundation

// The conversation's own wake-ups (kept by the app, not by Claude Code's
// session-only scheduler). Kept on disk like the timers, so they outlive an idle session and a relaunch. When one comes
// due it passes the gate for anything unasked and reaches the session as an event; one missed while the Mac was off
// comes once.
struct WakeUp: Codable, Equatable {
    var id = String(UUID().uuidString.prefix(6)).lowercased()
    var at: Date
    var note: String              // the session's own note of what to look at, in its words
    var every: Double? = nil      // minutes, for one that comes back
    var set = Date()
    static let most = 20, shortestEvery = 30.0, longestAhead = 60.0 * 24 * 60   // minutes: every half hour at most, 60 days ahead
}

@MainActor extension Model {
    func wakeUpsChanged() { if let wakeUpFile { Store.save(wakeUps, to: wakeUpFile) } }
    func loadWakeUps() {
        guard let wakeUpFile, let kept = Store.load([WakeUp].self, from: wakeUpFile) else { return }
        wakeUps = Array(kept.prefix(WakeUp.most))
    }
    static func wakeWords(_ w: WakeUp) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "EEE d MMM, HH:mm"
        return "\(w.id): \(f.string(from: w.at))\(w.every.map { ", then every \(Int($0)) minutes" } ?? ""): \(w.note)"
    }
    func wakeUpTool(_ args: [String: Any], now: Date = Date()) -> (Bool, String) {
        let string = { (key: String) in (args[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        switch string("action") {
        case "list": return (true, wakeUps.isEmpty ? "No wake-ups." : wakeUps.map(Self.wakeWords).joined(separator: "\n"))
        case "cancel":
            let id = string("id").lowercased()
            guard wakeUps.contains(where: { $0.id == id }) else { return (false, "No wake-up \(id). List them first.") }
            wakeUps.removeAll { $0.id == id }; wakeUpsChanged(); return (true, "Wake-up \(id) cancelled.")
        case "set":
            guard wakeUps.count < WakeUp.most else { return (false, "There are \(WakeUp.most) wake-ups already: cancel one first.") }
            let note = Plain.clean(string("note")).map { String($0.prefix(200)) } ?? ""
            guard !note.isEmpty else { return (false, "Say in a note what to look at when you wake.") }
            var at: Date?
            if let minutes = (args["in_minutes"] as? NSNumber)?.doubleValue { at = now.addingTimeInterval(minutes * 60) }
            else if let given = MacTools.parse(string("at")), !given.wholeDay { at = given.date }      // whatever the Mac's 12/24-hour setting
            guard let at, at > now, at.timeIntervalSince(now) <= WakeUp.longestAhead * 60 else { return (false, "Give a time in the next 60 days, as in_minutes or at.") }
            let every = (args["every_minutes"] as? NSNumber)?.doubleValue
            if let every, every < WakeUp.shortestEvery { return (false, "Every \(Int(WakeUp.shortestEvery)) minutes at the most.") }
            let w = WakeUp(at: at, note: note, every: every, set: now)
            wakeUps.append(w); wakeUps.sort { $0.at < $1.at }; wakeUpsChanged()
            return (true, "Set: \(Self.wakeWords(w)). It comes as an event, unless the user's quiet hours, a call or focus hold it.")
        default: return (false, "That isn't a wake-up action.")
        }
    }
    // Called a few times a second. A due one that the gate holds is told with the next request; one that can't be
    // told now (a request is running) waits for a free moment.
    func runWakeUps(now: Date) {
        guard let due = wakeUps.first(where: { $0.at <= now }) else { return }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.dateFormat = "EEE d MMM, HH:mm"
        let missed = now.timeIntervalSince(due.at) > 600 ? " It was due at \(f.string(from: due.at)); the Mac was off or busy." : ""
        let facts = "Your wake-up \(due.id) came. Your note: \(due.note)\(missed)"
        let gate = urgentGate(now: now)      // asked for by the user: urgent
        if let why = gate.held { holdUnasked(facts, why: why, now: now) }
        else if !happened("wake", facts, silent: gate.silent) { return }
        if let every = due.every, let i = wakeUps.firstIndex(of: due) {
            var next = due.at
            while next <= now { next = next.addingTimeInterval(every * 60) }      // missed ones come once
            wakeUps[i].at = next; wakeUps.sort { $0.at < $1.at }
        } else { wakeUps.removeAll { $0.id == due.id } }
        wakeUpsChanged()
    }
}
