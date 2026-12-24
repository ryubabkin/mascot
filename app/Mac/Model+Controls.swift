import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    @discardableResult func startFocus(minutes: Int = Focus.usual, now: Date = Date()) -> String {
        pausePastime(now: Date()); screenshot = nil
        countdowns.removeAll { $0.kind != nil }
        countdowns.append(Countdown(name: Language.pick("focus", "зосередження"), ends: now.addingTimeInterval(Double(minutes) * 60), seconds: minutes * 60, kind: "focus"))
        countdowns.sort { $0.ends < $1.ends }; countdownsChanged()
        waitingNotices.removeAll { $0.id.hasPrefix("focus|") }; notices.removeAll { $0.id.hasPrefix("focus|") }
        return Language.pick("Focus for \(Notices.minutes(minutes)). Reminders will wait for the break.", "Зосередження на \(Notices.minutes(minutes)). Нагадування зачекають до перерви.")
    }
    @discardableResult func endFocus() -> String {
        guard focus != nil else { return Language.pick("There's no focus session.", "Зараз немає сеансу зосередження.") }
        countdowns.removeAll { $0.kind != nil }; countdownsChanged()
        waitingNotices.removeAll { $0.id.hasPrefix("focus|") }; notices.removeAll { $0.id.hasPrefix("focus|") }
        return Language.pick("Focus ended.", "Зосередження завершено.")
    }
    // A focus timer that is up starts the break; a break that is up says so. (From runTimers.)
    func focusEnded(_ timer: Countdown, now: Date) {
        let late = now.timeIntervalSince(timer.ends) > Focus.missed
        waitingNotices.removeAll { $0.id.hasPrefix("focus|") }; notices.removeAll { $0.id.hasPrefix("focus|") }
        let notice: Notice
        if timer.kind == "break" {
            notice = Notice(id: "focus|over", heading: Language.pick("Break's over", "Перерву завершено"), title: Language.pick("Ready when you are.", "Можна продовжувати."), detail: "")
        } else {
            if !late {
                countdowns.append(Countdown(name: Language.pick("break", "перерва"), ends: now.addingTimeInterval(Double(Focus.rest) * 60), seconds: Focus.rest * 60, kind: "break"))
                countdowns.sort { $0.ends < $1.ends }; countdownsChanged()
                celebrateUntil = now.addingTimeInterval(Self.celebrationTime)
            }
            notice = Notice(id: "focus|break", heading: Language.pick("Focus done", "Зосередження завершено"),
                            title: Language.pick("Take a \(Focus.rest)-minute break.", "Перерва на \(Notices.minutes(Focus.rest))."), detail: Notices.minutes(timer.seconds / 60))
        }
        if !late { waitingNotices.insert(notice, at: 0) }     // ahead of what was held back
    }
}
