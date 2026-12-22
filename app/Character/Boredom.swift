// How tired its body is of each scene, from 0 to 1: a fact for its looks, and one border (a scene at 1 stops at the end
// of its round and hands over to one of its set below `fresh`; a set with none left brings a look). Which scenes to choose stays the
// looks' own: they see the numbers.
// While a scene plays its boredom grows by `grow` a minute, `slower` times slower while a fact its look tied it to holds
// (while=: dancing while sound plays). Once it stops it fades as B0 · (1 − (t / recover)²), gone after `recover` minutes.
// The user's touches are kept per scene (a stroke +1, a shake −1, fading 5% a day), and once a day `grow` and `recover`
// are tuned from what the day's shakes came after: a shake deep in a long run makes it tire sooner and rest longer, one
// just after boredom changed the scene the other way; within borders, at most 15% a day. A shake just after a scene
// began otherwise (its set going round, a look's choice) is the looks' to weigh: it is told to them.
// Kept on disk for each character, so a restart neither forgets nor refreshes what it is tired of.
import Foundation

// The judge gets only the already eligible request. Bind feedback locally to
// one actual showing, never to the most recent proposal or a same-name remake.
struct SceneLearning {
    private struct Showing {
        let name: String, made: Date, at: Date
        var turn: Int?
        var verdict: String?
    }
    private var latest: Showing?
    private var evidence: [Showing] = []
    var isEmpty: Bool { latest == nil && evidence.isEmpty }

    mutating func played(_ sketch: Sketch?, now: Date) {
        latest = sketch.map { Showing(name: $0.name, made: $0.made, at: now) }
    }
    mutating func request(turn: Int, eligible: Bool, now: Date) -> Bool {
        guard let item = latest, item.turn == nil else { return false }
        guard eligible, (0...60).contains(now.timeIntervalSince(item.at)) else { latest = nil; return false }
        latest?.turn = turn
        return true
    }
    mutating func feedback(_ value: String, turn: Int, now: Date) {
        guard var item = latest, item.turn == turn, (0...60).contains(now.timeIntervalSince(item.at)),
              ["welcomed", "disliked"].contains(value) else { return }
        latest = nil
        item.verdict = value
        evidence.removeAll { $0.name == item.name }
        evidence = Array((evidence + [item]).suffix(4))
    }
    func summary(_ kept: [Sketch], now: Date) -> String? {
        let hints = evidence.compactMap { item -> String? in
            guard let verdict = item.verdict, (0...21600).contains(now.timeIntervalSince(item.at)),
                  kept.contains(where: { $0.name == item.name && $0.made == item.made }) else { return nil }
            return "\(item.name) likely \(verdict)"
        }
        return hints.isEmpty ? nil : hints.joined(separator: ", ")
    }
}

struct Boredom: Codable, Equatable {
    struct Scene: Codable, Equatable { var level: Double; var stopped: Date? }
    struct Shakes: Codable, Equatable { var long = 0, afterBored = 0, afterRound = 0 }
    var history = ActivityHistory()
    var scenes: [String: Scene] = [:]
    var lastPlayed: [String: Date]?, playedSince: Date?      // when each scene last played, and since when that is kept (optional for older saved characters)
    var playing: String?
    var grow = Boredom.startGrow            // of 1, a minute
    var recover = Boredom.startRecover      // minutes
    var touches: [String: Double] = [:]
    var shakes = Shakes()                   // today's, by what they came after
    var day = ""
    var changed: Date?, changedBored = false      // when the scene playing last changed, and whether boredom changed it
    var lastDrawn: Date?                    // accepted into this character's sketchbook
    var drawingAttempts: [Date]?           // optional for older saved characters
    enum DrawingResult: String, Codable { case pending, kept, blocked, spent, interrupted, failed }
    var drawingResult: DrawingResult?

    // A failure leaves room for one later, independently chosen attempt.
    // Persist the reservation first so a restart cannot spin up new writers.
    func drawingDelay(_ now: Date) -> TimeInterval {
        guard Self.drawEvery > 0 else { return 0 }
        // The cost is told with each look and comes out of the day's allowance; the book's size is the other border.
        return max(0, (drawingAttempts?.last ?? lastDrawn).map { Self.drawEvery - now.timeIntervalSince($0) } ?? 0)
    }
    mutating func beganDrawing(_ now: Date) {
        drawingAttempts = Array(((drawingAttempts ?? []) + [now]).suffix(2))
        drawingResult = .pending
    }
    var ran = 0.0                           // seconds the scene playing has played since it began, sleep not counted
    var saved: Date?                        // when it was last kept on disk

    static let startGrow = 0.015, startRecover = 360.0, slower = 4.0
    static let fresh = 0.9      // a scene tired out comes back into its set's round once rested below this
    static let growBorders = 0.005...0.03, recoverBorders = 120.0...720.0, step = 0.15, fade = 0.95
    static let longRun = 60.0, soonAfter = 3.0      // minutes: a shake this deep in a run, or this soon after a change
    static var drawEvery: TimeInterval = 24 * 3600      // one attempt of its own a day, so that one that fails can't go round. A var only for the tests of drawing itself.

    func level(_ name: String, now: Date) -> Double {
        guard let s = scenes[name] else { return 0 }
        guard let stopped = s.stopped else { return s.level }
        let t = max(0, now.timeIntervalSince(stopped)) / 60
        return t >= recover ? 0 : s.level * (1 - (t / recover) * (t / recover))
    }
    // The body can start a rested scene below fresh. Invert the recovery curve from its stop time.
    func unavailable(_ plan: [String], now: Date) -> String? {
        let blocked = plan.compactMap { name -> String? in
            guard let scene = scenes[name], level(name, now: now) >= Self.fresh else { return nil }
            guard let stopped = scene.stopped else { return "\(name) (still playing)" }
            let threshold = recover * sqrt(max(0, 1 - Self.fresh / scene.level))
            let wait = max(1, Int(floor(threshold - now.timeIntervalSince(stopped) / 60)) + 1)
            return "\(name) (~\(wait) min)"
        }
        return blocked.isEmpty ? nil : "too tired to start again: " + blocked.joined(separator: ", ")
    }

    // At each sense: the scene playing now (nil: none) and the seconds since the last sense it played for.
    mutating func pass(_ name: String?, seconds: Double, tied: Bool, now: Date) {
        if playedSince == nil { playedSince = now; lastPlayed = scenes.compactMapValues(\.stopped) }
        if let name { lastPlayed?[name] = now }
        if name != playing {
            if let p = playing { scenes[p] = Scene(level: level(p, now: now), stopped: now) }
            if let n = name { scenes[n] = Scene(level: level(n, now: now), stopped: nil) }
            playing = name; ran = 0
        }
        if let n = name, seconds > 0, let s = scenes[n] {
            history.played(n, seconds: seconds, now: now)
            scenes[n]?.level = min(1, s.level + grow * seconds / 60 / (tied ? Self.slower : 1)); ran += seconds
        }
        scenes = scenes.filter { $0.key == playing || level($0.key, now: now) > 0 }
    }
    // A scene played once as a film (one it drew, played from its set): its length counts as playing it.
    mutating func played(_ name: String, seconds: Double, now: Date) {
        let was = playing
        pass(name, seconds: seconds, tied: false, now: now); pass(was, seconds: 0, tied: false, now: now)
    }
    // A scene began: by boredom handing over, or otherwise (its set going round, a look's choice, after a stroke).
    mutating func began(bored: Bool, now: Date) { changed = now; changedBored = bored }
    // A stroke or a shake, with the scene that played and for how long; what it came after, told to the looks.
    // ran: the minutes it had played, sleep not counted.
    mutating func touched(_ kind: String, scene: String?, ran: Double, now: Date) -> String {
        let soon = changed.map { now.timeIntervalSince($0) < Self.soonAfter * 60 } ?? false
        guard let scene else { return "" }
        if kind == "stroked" { touches[scene, default: 0] += 1; return " while you played \(scene)" }
        if ran >= Self.longRun { shakes.long += 1; return " while you played \(scene), \(Int(ran)) min in a row" }
        if soon, ran < Self.soonAfter {
            if changedBored { shakes.afterBored += 1; return " just after your body changed to \(scene), tired of the scene before" }
            shakes.afterRound += 1; return " just after your body began \(scene)"
        }
        touches[scene, default: 0] -= 1
        return " while you played \(scene)"
    }
    // Once a day: the touches fade, and growth and recovery are tuned from the day's shakes.
    mutating func newDay(_ key: String) {
        guard key != day else { return }
        if !day.isEmpty {
            touches = touches.mapValues { $0 * Self.fade }.filter { abs($0.value) >= 0.05 }
            let n = shakes.long + shakes.afterBored
            if n > 0 {
                let f = min(1 + Self.step, max(1 - Self.step, 1 + Self.step * Double(shakes.long - shakes.afterBored) / Double(n)))
                grow = min(Self.growBorders.upperBound, max(Self.growBorders.lowerBound, grow * f))
                recover = min(Self.recoverBorders.upperBound, max(Self.recoverBorders.lowerBound, recover * f))
            }
        }
        shakes = Shakes(); day = key
    }
    // For its looks: each scene above a tenth, most tired first.
    func text(now: Date) -> String? {
        let tired = scenes.keys.map { ($0, level($0, now: now)) }.filter { $0.1 >= 0.1 }.sorted { $0.1 > $1.1 }
        guard !tired.isEmpty else { return nil }
        return tired.map { "\($0.0) \(Int(($0.1 * 100).rounded()))%\($0.0 == playing ? " (playing)" : "")" }.joined(separator: ", ")
    }
    // For its looks: the pastimes it has not played today, longest ago first, those alike in an order of the day's own, so no name is always first. By whole days, so the line changes once a day
    // or when one of them plays. A fact only: without it, a scene it never thought of was nowhere in what it saw.
    func unplayed(_ names: [String], now: Date, calendar: Calendar = .current) -> String? {
        guard let since = playedSince else { return nil }
        func days(_ d: Date) -> Int { calendar.dateComponents([.day], from: calendar.startOfDay(for: d), to: calendar.startOfDay(for: now)).day ?? 0 }
        func ago(_ n: Int) -> String { n <= 0 ? "today" : n == 1 ? "yesterday" : "\(n) days ago" }
        let today = UInt64(max(0, calendar.startOfDay(for: now).timeIntervalSinceReferenceDate))
        func rank(_ name: String) -> UInt64 { "\(today) \(name)".utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 } }
        let names = names.sorted { rank($0) < rank($1) }
        let never = names.filter { lastPlayed?[$0] == nil }
        var before: [(name: String, days: Int)] = []
        for name in names { if let at = lastPlayed?[name], days(at) > 0 { before.append((name, days(at))) } }
        before.sort { a, b in a.days == b.days ? rank(a.name) < rank(b.name) : a.days > b.days }
        var parts: [String] = []
        if !never.isEmpty { parts.append("not once since this record began (\(ago(days(since)))): " + never.joined(separator: ", ")) }
        if !before.isEmpty { parts.append("last played: " + before.map { "\($0.name) \(ago($0.days))" }.joined(separator: ", ")) }
        return parts.isEmpty ? nil : parts.joined(separator: "; ")
    }
    func touchesText() -> String? {
        let kept = touches.filter { abs($0.value) >= 0.1 }.sorted { $0.value > $1.value }
        guard !kept.isEmpty else { return nil }
        return kept.map { "\($0.key) \($0.value > 0 ? "+" : "")\(String(format: "%.1f", $0.value))" }.joined(separator: ", ")
    }

    static func file(_ character: String) -> URL { Setup.profile.file("boredom-\(character).json") }
    // Loaded after a restart or a change of character: what played until it was kept has rested since.
    static func load(_ character: String, now: Date = Date()) -> Boredom {
        var b = Store.load(Boredom.self, from: file(character), template: Boredom()) ?? Boredom()
        if let p = b.playing { b.scenes[p] = Scene(level: b.scenes[p]?.level ?? 0, stopped: b.saved ?? now); b.playing = nil; b.ran = 0 }
        return b
    }
    mutating func save(_ character: String, now: Date = Date()) { saved = now; Store.save(self, to: Self.file(character)) }
}
