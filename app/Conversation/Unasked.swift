import AppKit
import os

// Part of the Model (Model.swift): the one gate for anything it says or does unasked. A border, not a
// rule of behaviour: whether something is worth saying is the conversation's own judgement; this only says when
// nothing unasked may reach the user. What it holds is told to the conversation with the user's next request.
@MainActor extension Model {
    // Quiet hours, whole hours from and to (Settings; equal hours: none). The night may run past midnight.
    static var quietHours: (from: Int, to: Int) {
        (UserDefaults.standard.object(forKey: "quietFrom") as? Int ?? 0, UserDefaults.standard.object(forKey: "quietTo") as? Int ?? 0)
    }
    static func inQuietHours(_ now: Date, from: Int, to: Int) -> Bool {
        guard from != to else { return false }
        let hour = Calendar.current.component(.hour, from: now)
        return from < to ? (hour >= from && hour < to) : (hour >= from || hour < to)
    }
    // Why nothing unasked may reach the user now, or nil. "moving": a scene, which "Reduce motion" stops too.
    func unaskedHold(now: Date, moving: Bool = false) -> String? {
        if let border = urgentBorder(now: now) { return border }
        if desktopUnavailable { return "desktop unavailable" }
        if moving && reduceMotion() { return "Reduce motion" }
        return nil
    }
    // The times the user keeps free of anything unasked: a shared screen, quiet hours, a call, focus.
    func urgentBorder(now: Date) -> String? {
        if now < shakeUntil { return "paused by shake" }
        if presenting || sharedHolds { return "a shared screen" }
        let q = Self.quietHours
        if Self.inQuietHours(now, from: q.from, to: q.to) { return "quiet hours" }
        if inCallNow { return "a call" }
        if holdingAlerts { return "focus" }
        return nil
    }
    // Urgent things: what the user asked to be told (a wake-up, a page watched, a reminder, a meeting;
    // a timer is an alarm and rings as before), and an answer of a look at macOS's warning that it marked urgent.
    // Within those borders they wait, unless "Appear if urgent" is on (on to begin
    // with): then they appear, shown under a "!", not spoken, on a private display; one click closes them.
    var urgentAppears: Bool { preference("urgentAppear", true) }
    // held: why it waits (told with the next request); silent: it appears under the "!", not spoken.
    func urgentGate(now: Date) -> (held: String?, silent: Bool) {
        guard let border = urgentBorder(now: now) else { return (nil, false) }
        if now < shakeUntil || presenting || sharedHolds { return (border, false) }
        return urgentAppears ? (nil, true) : (border, false)
    }
    // Asks the gate. There is no count of a day: how often it speaks up is its own
    // judgement, paid from the day's allowance of tokens (bridge/allowance.mjs). Held: "facts", when given, wait for the
    // user's next request.
    @discardableResult func mayGoUnasked(_ facts: String? = nil, moving: Bool = false, now: Date = Date()) -> Bool {
        if let why = unaskedHold(now: now, moving: moving) {
            if let facts, !facts.isEmpty { holdUnasked(facts, why: why, now: now) }
            return false
        }
        return true
    }
    func holdUnasked(_ facts: String, why: String, now: Date, keep: Int = 400) {
        let f = DateFormatter(); f.dateFormat = "HH:mm"
        heldUnasked = Array((heldUnasked + ["\(f.string(from: now)), held for \(why): \(facts.prefix(keep))"]).suffix(Self.heldUnaskedKept))
    }
    static let heldUnaskedKept = 6

    // The watcher only reports whether capture is active. Without display identity
    // the same visibility policy applies to all displays. Debounce restoration, never the initial hide.
    static let sharingRecovery = 2.0
    func watchSharing(now: Date) {
        let watched = screenShared()
        if watched && !sharedHolds && ScreenWatch.ownCapture(at: now) { return }      // its own picture, not a shared screen
        if watched {
            sharingClearSince = nil
            sharedHolds = true
            if !presenting { presenting = true }
        } else if sharedHolds {
            let clearSince = sharingClearSince ?? now
            sharingClearSince = clearSince
            if now.timeIntervalSince(clearSince) >= Self.sharingRecovery {
                sharedHolds = false
                presenting = false
            }
        }
    }

}

// The window server's own answer to "is anything watching the screen?" (SkyLight, read without capturing anything
// and without Screen Recording access). Measured with Google Meet: false, then true from the moment the
// screen was shared.
enum ScreenWatch {
    private typealias Present = @convention(c) () -> Bool
    private static let present: Present? = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        .flatMap { dlsym($0, "CGSIsScreenWatcherPresent") }.map { unsafeBitCast($0, to: Present.self) }
    static func watched() -> Bool { present?() ?? false }
    // Whether this macOS still has it: if not, a shared screen goes unnoticed, and Settings says so.
    static var available: Bool { present != nil }
    // Buddy's own still pictures (a look, a game's glance, a drawing's check on its window) are a watcher too: while
    // one is taken, and a moment after, a watcher seen is its own, not a shared screen.
    private static let own = OSAllocatedUnfairLock(initialState: (running: 0, until: Date.distantPast))
    static let ownLingers = 0.6
    static func capturing<T>(_ work: () async throws -> T) async rethrows -> T {
        own.withLock { $0.running += 1 }
        defer { own.withLock { $0.running -= 1 }; noteOwn(until: Date().addingTimeInterval(ownLingers)) }
        return try await work()
    }
    static func noteOwn(until: Date) { own.withLock { $0.until = max($0.until, until) } }
    static func ownCapture(at now: Date) -> Bool { own.withLock { $0.running > 0 || now < $0.until } }
}
