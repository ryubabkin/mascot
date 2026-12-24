import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // Does what was asked of the timers and says what was done. Claude's `timer` tool comes here too.
    @discardableResult func doTimer(_ wanted: TimerAction, now: Date) -> (ok: Bool, line: String) {
        switch wanted {
        case .set(let seconds, let name): return startTimer(seconds: seconds, name: name, now: now)
        case .at(let hour, let minute, let name):
            guard var ends = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: now) else { return (false, Language.pick("I can't set that time.", "Не можу поставити такий час.")) }
            if ends <= now { ends = Calendar.current.date(byAdding: .day, value: 1, to: ends) ?? ends.addingTimeInterval(86_400) }
            let at = String(format: "%02d:%02d", hour, minute)
            let set = startTimer(seconds: max(1, Int(ends.timeIntervalSince(now).rounded())), name: name, now: now)
            return set.ok ? (true, Language.pick("Timer set for \(at).", "Таймер поставлено на \(at).")) : set
        case .left(let name):
            guard !countdowns.isEmpty else { return (false, Self.noTimer) }
            let asked = name.isEmpty ? countdowns : matching(name)
            guard !asked.isEmpty else { return (false, Self.noTimerCalled(name)) }
            let lines = asked.prefix(3).map { t in Countdown.words(t.left(now)) + (t.name.isEmpty ? "" : Language.pick(" on the \(t.name) timer", " на таймері «\(t.name)»")) }
            return (true, Language.pick("\(lines.joined(separator: ", ")) left.", "Залишилося: \(lines.joined(separator: ", ")).")
                    + (asked.count > 3 ? Language.pick(" And \(asked.count - 3) more.", " І ще \(asked.count - 3).") : ""))
        case .add(let seconds, let name):
            guard !countdowns.isEmpty else { return (false, Self.noTimer) }
            let asked = name.isEmpty ? countdowns : matching(name)
            guard asked.count == 1, let i = countdowns.firstIndex(where: { $0.id == asked[0].id }) else {
                return (false, asked.isEmpty ? Self.noTimerCalled(name) : Self.whichTimer)
            }
            guard countdowns[i].left(now) + seconds <= Countdown.longest else { return (false, Language.pick("A timer can run for a day at most.", "Таймер може йти щонайбільше добу.")) }
            countdowns[i].ends = countdowns[i].ends.addingTimeInterval(Double(seconds)); countdowns[i].seconds += seconds
            let left = countdowns[i].left(now)
            countdownsChanged()
            return (true, Language.pick("Added. \(Countdown.words(left)) left.", "Додав. Залишилося \(Countdown.words(left))."))
        case .cancel(let name):
            guard !countdowns.isEmpty else { return (false, Self.noTimer) }
            let asked = name.isEmpty ? countdowns : matching(name)
            guard asked.count == 1 else { return (false, asked.isEmpty ? Self.noTimerCalled(name) : Self.whichTimer) }
            countdowns.removeAll { $0.id == asked[0].id }; countdownsChanged()
            return (true, Language.pick("Timer cancelled.", "Таймер скасовано."))
        case .cancelAll:
            guard !countdowns.isEmpty else { return (false, Self.noTimer) }
            countdowns = []; countdownsChanged()
            return (true, Language.pick("All timers cancelled.", "Усі таймери скасовано."))
        }
    }
    static var noTimer: String { Language.pick("There's no timer running.", "Зараз немає таймерів.") }
    static var whichTimer: String { Language.pick("There's more than one timer. Which one, by name?", "Таймерів кілька. Який саме, за назвою?") }
    static func noTimerCalled(_ name: String) -> String { Language.pick("There's no \(name) timer.", "Немає таймера «\(name)».") }
    func matching(_ name: String) -> [Countdown] {
        let exact = countdowns.filter { $0.name.lowercased() == name.lowercased() }
        return exact.isEmpty ? countdowns.filter { !$0.name.isEmpty && Countdown.sameName($0.name, name) } : exact
    }
    func startTimer(seconds: Int, name: String, now: Date) -> (ok: Bool, line: String) {
        guard (1...Countdown.longest).contains(seconds) else { return (false, Language.pick("A timer can run for a day at most.", "Таймер може йти щонайбільше добу.")) }
        guard countdowns.count < Countdown.most else { return (false, Language.pick("That's too many timers already.", "Таймерів уже забагато.")) }
        let name = Countdown.cleanName(name)
        countdowns.append(Countdown(name: name, ends: now.addingTimeInterval(Double(seconds)), seconds: seconds))
        countdownsChanged(); pausePastime(now: Date())
        let length = Countdown.words(seconds)
        return (true, name.isEmpty ? Language.pick("Timer set for \(length).", "Таймер на \(length).")
                                   : Language.pick("\(name.prefix(1).uppercased() + name.dropFirst()) timer set for \(length).", "Таймер «\(name)» на \(length)."))
    }
    func countdownsChanged() {
        countdowns.sort { $0.ends < $1.ends }
        if let countdownFile { Store.save(countdowns, to: countdownFile) }
    }
    // Timers set before the app was last closed. One long past is forgotten.
    func loadCountdowns(now: Date = Date()) {
        guard let countdownFile, let kept = Store.load([Countdown].self, from: countdownFile) else { return }
        countdowns = Array(kept.filter { now.timeIntervalSince($0.ends) < 86_400 }.sorted { $0.ends < $1.ends }.prefix(Countdown.most))
    }
    // Called a few times a second. A timer that is up rings ahead of other alerts, during focus too.
    func runTimers(now: Date) {
        let ended = countdowns.filter { $0.ends <= now }
        guard !ended.isEmpty else { return }
        countdowns.removeAll { $0.ends <= now }; countdownsChanged()
        for timer in ended where timer.kind != nil { focusEnded(timer, now: now) }
        let due = ended.filter { $0.kind == nil }
        guard !due.isEmpty else { return }
        stopHiding(); endChase()
        for timer in due.reversed() {
            let late = now.timeIntervalSince(timer.ends)
            let title = timer.name.isEmpty ? Language.pick("Your timer for \(Countdown.words(timer.seconds))", "Ваш таймер на \(Countdown.words(timer.seconds))")
                                           : Language.pick("\(timer.name.prefix(1).uppercased() + timer.name.dropFirst()) timer", "Таймер «\(timer.name)»")
            let detail = late < Countdown.lateAfter ? "" : Language.pick("It ran out \(Notices.minutes(Int(late / 60))) ago.", "Мав спрацювати \(Notices.minutes(Int(late / 60))) тому.")
            waitingNotices.insert(Notice(id: "timer|\(timer.id)", heading: Language.pick("Time's up", "Час вийшов"), title: title, detail: detail), at: 0)
        }
        // While it can't speak (busy, or a card waits for a click), the sound is not held back.
        if (busy || speaking || ears.capturing || !approvals.isEmpty || !questions.isEmpty) && !inCallNow {
            onAlert?("timer sound")
            if testSend == nil && testDeliver == nil { NSSound(named: "Glass")?.play() }
        }
    }

    // Claude's timer tool.
    func timerTool(_ args: [String: Any]) -> (Bool, String) {
        let name = Countdown.cleanName(args["name"] as? String ?? "")
        let seconds = Int((((args["minutes"] as? NSNumber)?.doubleValue ?? 0) * 60).rounded()) + ((args["seconds"] as? NSNumber)?.intValue ?? 0)
        switch args["action"] as? String ?? "" {
        case "set": return doTimer(.set(seconds: seconds, name: name), now: Date())
        case "add": return doTimer(.add(seconds: max(1, seconds), name: name), now: Date())
        case "cancel": return doTimer(.cancel(name: name), now: Date())
        case "cancel_all": return doTimer(.cancelAll, now: Date())
        case "list":
            let now = Date()
            return (true, countdowns.isEmpty ? "No timer is running." : countdowns.map { "\($0.name.isEmpty ? "unnamed" : $0.name): \(Countdown.clock($0.left(now))) left" }.joined(separator: "; "))
        default: return (false, "That isn't a timer action.")
        }
    }
}
