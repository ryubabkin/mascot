// Timers: several at once, by name, counting down above the mascot. They are the app's own, so
// setting one needs no click and no calendar or reminder. They survive a restart, but can't wake a
// sleeping Mac: one that ran out meanwhile rings on waking and says so.
import Foundation

struct Countdown: Equatable, Identifiable, Codable {
    var id = UUID()
    var name: String            // "pasta", or empty
    var ends: Date
    var seconds: Int            // what it was set to
    var kind: String? = nil     // "focus" (quiets alerts until it ends) or "break" (follows a focus one); nil: a plain timer

    static let most = 20, longest = 24 * 3600
    static let lateAfter = 60.0     // rang this long after its time: say so

    func left(_ now: Date) -> Int { max(0, Int(ends.timeIntervalSince(now).rounded(.up))) }

    // "4:59", or "1:02:00" from an hour up.
    static func clock(_ s: Int) -> String {
        s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    // "1 hour 30 minutes", in the form that follows "for" in either language.
    static func words(_ s: Int) -> String {
        var parts: [String] = []
        let hours = s / 3600, minutes = s / 60 % 60, seconds = s % 60
        func uk(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
            "\(n) " + ((11...14).contains(n % 100) ? many : n % 10 == 1 ? one : (2...4).contains(n % 10) ? few : many)
        }
        if hours > 0 { parts.append(Language.pick(hours == 1 ? "1 hour" : "\(hours) hours", uk(hours, "годину", "години", "годин"))) }
        if minutes > 0 { parts.append(Notices.minutes(minutes)) }
        if seconds > 0 || parts.isEmpty { parts.append(Language.pick(seconds == 1 ? "1 second" : "\(seconds) seconds", uk(seconds, "секунду", "секунди", "секунд"))) }
        return parts.joined(separator: " ")
    }

    // Names are said in different forms ("паста", "пасти"), so the start of the word is enough.
    static func sameName(_ a: String, _ b: String) -> Bool {
        let x = a.lowercased(), y = b.lowercased()
        if x == y { return true }
        let stem = max(3, min(x.count, y.count) - 2)
        return min(x.count, y.count) >= 3 && x.prefix(stem) == y.prefix(stem)
    }

    // A name as typed or said, or as Claude gives it: short, letters, digits and spaces.
    static func cleanName(_ name: String) -> String {
        String(name.replacingOccurrences(of: "[^\\p{L}\\p{N} '’-]", with: " ", options: .regularExpression)
            .split(separator: " ").joined(separator: " ").prefix(30))
    }
}

// What is asked of the timers: by the `timer` tool (Model+Timers.swift, doTimer). Phrases no longer reach it.
enum TimerAction: Equatable {
    case set(seconds: Int, name: String)
    case at(hour: Int, minute: Int, name: String)
    case left(name: String)
    case add(seconds: Int, name: String)
    case cancel(name: String)
    case cancelAll
}
