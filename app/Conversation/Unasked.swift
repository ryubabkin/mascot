import AppKit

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
        if moving && reduceMotion() { return "Reduce motion" }
        return nil
    }
    // The times the user keeps free of anything unasked: a shared screen, quiet hours, a call, focus.
    func urgentBorder(now: Date) -> String? {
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
    // with): then they appear, shown under a "!", not spoken, also on a shared screen; one click closes them.
    var urgentAppears: Bool { preference("urgentAppear", true) }
    // held: why it waits (told with the next request); silent: it appears under the "!", not spoken.
    func urgentGate(now: Date) -> (held: String?, silent: Bool) {
        guard let border = urgentBorder(now: now) else { return (nil, false) }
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

    // A shared or recorded screen (it must notice by itself). The
    // window server says whether anything is watching the screen (checked once a second); a moment of its own
    // captures (a look, a game's glance) is too short to count. While the screen is shared and the user is not
    // talking to it, the mascot and the stickers hide and nothing unasked goes. Called in any way (the wake phrase,
    // Fn, typing), or with an answer, a card or a question still open, it shows; once that is over it hides again.
    // Settings can switch it off ("hideWhenShared"), for a Mac where something always watches the screen.
    static let sharedAfter = 3.0
    var hidesWhenShared: Bool { UserDefaults.standard.object(forKey: "hideWhenShared") as? Bool ?? true }
    // The user is with it: called, talking, typing, or a card of theirs waits. An event turn of its own is not that.
    var talking: Bool { awake || (busy && eventTurn != turn) || typing || speaking || ears.capturing || transcribing || (!(approvals.isEmpty && questions.isEmpty) && !urgent) || hiding != nil || chase != nil }
    // Something urgent shows on a shared screen too, until a click; the screen stays a border meanwhile (sharedHolds).
    var engaged: Bool { talking || busy || urgent || notices.contains(where: \.urgent) }
    func watchSharing(now: Date) {
        if now.timeIntervalSince(sharingChecked) >= 1 {
            sharingChecked = now
            if hidesWhenShared && screenShared() { sharedSince = sharedSince ?? now } else { sharedSince = nil }
        }
        let shared = sharedSince.map { now.timeIntervalSince($0) >= Self.sharedAfter } ?? false
        if sharedHolds != (shared && !talking) { sharedHolds = shared && !talking }
        let hide = shared && !engaged
        if presenting != hide { presenting = hide }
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
}
