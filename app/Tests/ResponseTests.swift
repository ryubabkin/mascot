import Foundation

extension SelfTests {
    static func responses(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-responses" else { return }
        let suite = UUID().uuidString, now = Date()
        let defaults = UserDefaults(suiteName: suite)!
        let book = ResponsePreferences(defaults)
        let dir = "/private/tmp/" + suite, file = dir + "/sample"
        do {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: false)
            try "ok".write(toFile: file, atomically: true, encoding: .utf8)
        } catch { exit(1) }
        let scope = ArchiveGrant(folder: dir, content: false, session: false)!
        let base = ResponsePreference(id: UUID(), text: "Brief", folder: nil, expires: nil)
        book.save(base)
        book.save(ResponsePreference(id: UUID(), text: "Risks", folder: scope, expires: nil))
        book.save(ResponsePreference(id: UUID(), text: "Detailed", folder: nil, expires: now.addingTimeInterval(60)))
        let scoped = book.context([file], now: now) == ["Detailed", "Risks", "Brief"]
        let mixed = book.context([file, dir + "-other/x"], now: now) == ["Detailed", "Brief"]
        let expired = book.context([], now: now.addingTimeInterval(60)) == ["Brief"]
        book.save(nil, replacing: base.id)
        let forgotten = ResponsePreferences(defaults).context([], now: now).isEmpty
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(atPath: dir)
        print("project, mixed, expiry, forget", scoped, mixed, expired, forgotten)
        exit(scoped && mixed && expired && forgotten ? 0 : 1)
    }
}
