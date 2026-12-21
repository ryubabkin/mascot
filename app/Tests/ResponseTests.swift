import Foundation

extension SelfTests {
    static func responses(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-responses" else { return }
        let suite = UUID().uuidString, now = Date()
        let defaults = UserDefaults(suiteName: suite)!
        let book = ResponsePreferences(defaults)
        let base = ResponsePreference(id: UUID(), text: "Brief", expires: nil)
        book.save(base)
        book.save(ResponsePreference(id: UUID(), text: "Detailed", expires: now.addingTimeInterval(60)))
        let context = book.context(now: now) == ["Detailed", "Brief"]
        let expired = book.context(now: now.addingTimeInterval(60)) == ["Brief"]
        var feedback = AttentionHistory()
        func record(_ answer: String, _ turn: Int) {
            feedback.offered(shown: false, sound: false, now: now)
            _ = feedback.request(turn: turn, eligible: true, now: now)
            feedback.feedback(answer, turn: turn, now: now)
        }
        feedback.offered(shown: false, sound: false, now: now)
        feedback.react(.stopped, now: now)
        record("less", 1)
        let single = feedback.draft(now: now) == nil
        record("less", 2)
        let proposed = feedback.draft(now: now) == .less &&
            ResponsePreferences(defaults).context(now: now) == ["Brief"] &&
            feedback.draft(now: now.addingTimeInterval(21601)) == nil
        record("more", 3)
        let conflict = feedback.draft(now: now) == nil
        book.save(nil, replacing: base.id)
        let forgotten = ResponsePreferences(defaults).context(now: now).isEmpty
        defaults.removePersistentDomain(forName: suite)
        print("general, expiry, single, proposal only, conflict, forget", context, expired, single, proposed, conflict, forgotten)
        exit(context && expired && single && proposed && conflict && forgotten ? 0 : 1)
    }
}
