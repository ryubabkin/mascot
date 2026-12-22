import Foundation

// Self-tests (boredom: how tired its body is of each scene, Boredom.swift). Started by --selftest-boredom.
@MainActor extension SelfTests {
    static func reflection(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-reflection" else { return }
        UserDefaults.standard.setVolatileDomain(["debug": true, "speak": false, "wake": false, "quietFrom": 0, "quietTo": 0], forName: UserDefaults.argumentDomain)
        var wrong = 0
        func check(_ name: String, _ ok: Bool) { print(ok ? "PASS" : "FAIL", name); if !ok { wrong += 1 } }
        let m = Model(), now = Date().addingTimeInterval(120)
        let log = UsageLog(file: FileManager.default.temporaryDirectory.appending(path: "reflection-\(UUID().uuidString).jsonl"))
        m.usageLog = log
        m.reduceMotion = { false }; m.userPresent = { true }
        var writes = 0
        m.testSend = { if $0["type"] as? String == "write_scene" { writes += 1 } }
        let look: [String: Any] = ["id": m.aroundId, "kinds": ["own"], "scene": "new", "what": "folds paper"]
        let frames: [[[Any]]] = (0..<15).map { i in [["r", Double(i), 0, 1, 1, "#ffffff", 1]] }
        let film: [String: Any] = ["name": "fold", "about": "folds paper", "when": "any", "fps": 15, "seconds": 1, "frames": frames]
        let success: [String: Any] = ["script": "scene = { }", "film": film]
        m.applyLook(look, now: now, waited: true)
        check("busy looks spend nothing", writes == 0 && m.boredom.drawingAttempts == nil)
        m.applyLook(look, now: now)
        let first = m.performId
        m.applyLook(look, now: now)
        check("one quiet writer and no foreground wait", writes == 1 && m.awaiting == nil && m.reflection?.id == first)
        var blocked = success; blocked["blocked"] = true
        m.sceneArrived(id: first, blocked, now: now)
        check("a veto cannot keep even a supplied film", m.book.named("fold") == nil && m.boredom.lastDrawn == nil && m.boredom.drawingResult == .blocked)
        let restored = try? JSONDecoder().decode(Boredom.self, from: JSONEncoder().encode(m.boredom))
        let later = now.addingTimeInterval(86400)
        check("failure survives restart with a bounded retry", restored?.drawingDelay(now) == 86400 && restored?.drawingDelay(later) == 0)
        m.applyLook(look, now: now.addingTimeInterval(90))
        check("no immediate retry", writes == 1)
        m.applyLook(look, now: later)
        let twice = m.boredom
        check("a second attempt the next day", writes == 2 && twice.drawingDelay(later) == 86400)
        m.sceneArrived(id: first, success, now: later)
        check("stale writer cannot take the new opportunity", m.book.named("fold") == nil && m.reflection != nil)
        m.sceneArrived(id: m.performId, success, now: later)
        check("an accepted one stays silent, and the next can be a day later", m.boredom.lastDrawn == later &&
              m.boredom.drawingDelay(later) == 86400 && m.book.named("fold")?.shown == 0 && m.performance == nil && m.text.isEmpty)
        var looks = LooksToday()
        looks.add(kinds: ["feed", "feed"], tokens: 9400, words: true, now: now); looks.add(kinds: ["feed", "calendar"], tokens: 2100, words: false, now: now)
        check("today's looks are told as counts, by what woke them", looks.text(now: now) == "2, 11K tokens, 1 with words; woken by feed 2 (words 1), calendar 1 (words 0)")
        let next = now.addingTimeInterval(86400 * 1.5), gone = looks.text(now: next) == nil
        looks.add(kinds: ["own"], tokens: 1000, words: false, now: next)
        check("a new day starts from nothing", gone && looks.looks == 1 && looks.kinds == ["own": 1])
        m.boredom = Boredom()
        m.applyLook(look, now: later)
        let lost = m.performId
        m.sceneArrived(id: lost, success, now: later.addingTimeInterval(910))
        check("lost responses release the writer and late results cannot revive it", m.reflection == nil && m.book.named("fold two") == nil && m.boredom.drawingResult == .interrupted)
        let outcomes = log.entries().filter { $0["event"] as? String == "reflection" }
        check("reflection logs decisions and endings once without scene content",
              outcomes.compactMap { $0["kind"] as? String } == ["unavailable", "pending", "drawing", "blocked", "cooldown", "pending", "kept", "pending", "interrupted"] &&
              outcomes.allSatisfy { Set($0.keys) == ["time", "event", "kind"] })
        m.usageLog = nil
        try? FileManager.default.removeItem(at: log.file)
        guard let sketch = m.book.named("fold"), let rendered = Film(film) else { print("FAIL missing sketch"); exit(1) }
        let reopened = try? JSONDecoder().decode(Sketch.self, from: JSONEncoder().encode(sketch))
        check("a silent reflection retains its origin before its first playback", reopened?.reflected == true && reopened?.shown == 0)
        m.perform(Performance(name: sketch.name, scene: .init(script: sketch.script, film: rendered)), now: later)
        check("one eligible follow-up per showing", m.sceneLearning.request(turn: 5, eligible: true, now: later) &&
              !m.sceneLearning.request(turn: 6, eligible: true, now: later))
        m.sceneLearning.feedback("disliked", turn: 6, now: later)
        check("another turn cannot teach", m.sceneLearning.summary(m.book.kept, now: later) == nil)
        m.sceneLearning.feedback("welcomed", turn: 5, now: later)
        check("a reaction is tied to actual playback", m.aroundText(now: later).contains("fold likely welcomed"))
        m.sceneLearning.played(sketch, now: later)
        _ = m.sceneLearning.request(turn: 7, eligible: true, now: later)
        m.sceneLearning.feedback("disliked", turn: 7, now: later)
        check("a correction replaces the prior hint and expires", m.sceneLearning.summary(m.book.kept, now: later) == "fold likely disliked" &&
              m.sceneLearning.summary(m.book.kept, now: later.addingTimeInterval(21601)) == nil)
        m.sceneLearning.played(sketch, now: later)
        check("private reactions stay out", !m.sceneLearning.request(turn: 8, eligible: false, now: later))
        m.sceneLearning.played(sketch, now: later)
        check("late reactions stay out", !m.sceneLearning.request(turn: 9, eligible: true, now: later.addingTimeInterval(61)))
        _ = m.book.remove("fold")
        check("deletion removes feedback", m.sceneLearning.summary(m.book.kept, now: later) == nil)
        m.performance = nil
        m.boredom = Boredom()
        m.applyLook(look, now: later)
        let pending = m.reflection?.id
        for index in 0..<Sketchbook.most {
            m.book.add(name: "paper " + String(UnicodeScalar(97 + index / 26)!) + String(UnicodeScalar(97 + index % 26)!), about: "paper", when: ["any"], script: "scene = { }")
        }
        let names = m.book.kept.map(\.name)
        m.sceneArrived(id: pending ?? -1, success, now: later)
        check("a book that filled during review cannot lose an unrelated scene",
              pending != nil && m.book.full && m.book.kept.map(\.name) == names && m.boredom.lastDrawn == nil)
        let firstName = names[0]
        m.book.add(name: "variation", about: "different", when: ["any"], script: "new", preserving: firstName)
        check("saving a variation in a full book protects the original", m.book.named(firstName) != nil && m.book.named("variation") != nil)
        giveTestPastimes()
        let r = Model()
        r.reduceMotion = { false }; r.busy = true
        var sent: [[String: Any]] = []
        r.testSend = { if $0["type"] as? String == "write_scene" { sent.append($0) } }
        r.book.add(name: "first fold", about: "paper", when: ["any"], script: "original")
        guard let gesture = r.playable.first?.name else { print("FAIL missing gesture"); exit(1) }
        let stage: [String: Any] = ["scene": "new", "from": "first fold", "what": "folds paper twice", "wait": true, "during": gesture]
        r.take(stage: stage, now: later)
        check("one local gesture accompanies one request with the exact saved source",
              sent.count == 1 && sent.first?["source"] as? String == "original" && r.askedMood?.name == gesture && r.awaiting?.id == r.performId)
        r.sceneArrived(id: r.performId, success, now: later)
        check("reviewed result replaces the gesture and leaves the source intact",
              r.askedMood == nil && r.performance?.name == "fold" && r.book.named("fold")?.reflected == false && r.book.named("first fold")?.script == "original")
        r.dropPerformance()
        r.book.reject("first fold")
        r.take(stage: stage, now: later)
        check("a rejected source is unavailable", sent.count == 2 && sent.last?["source"] == nil)
        r.dropPerformance()
        r.reduceMotion = { true }
        r.take(stage: stage, now: later)
        check("reduce motion prevents both gesture and commission", sent.count == 2 && r.askedMood == nil)
        exit(wrong == 0 ? 0 : 1)
    }

    static func boredom(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-boredom" {
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }
                let t0 = Date(timeIntervalSince1970: 1_800_000_000)
                var history = ActivityHistory()
                history.chose(["kite", "coffee"], now: t0)
                history.chose(["coffee", "kite"], now: t0 + 10)
                history.started("kite", now: t0)
                history.played("kite", seconds: 40, now: t0 + 40)
                history.played("kite", seconds: 30, now: t0 + 70)
                history.ended("kite", reason: "interrupted", now: t0 + 70)
                let recent = history.summary(for: ["kite", "coffee"], now: t0 + 80) ?? ""
                check("an event burst counts choices separately from actual play",
                      recent.contains("2 times over less than a minute") && recent.contains("kite 1 min") && recent.contains("kite interrupted"))
                check("recent activity expires during sleep", history.summary(for: ["coffee", "kite"], now: t0 + 7300) == nil)
                history.chose([], now: t0 + 90)
                check("chosen rest ends a streak", history.summary(for: [], now: t0 + 91)?.contains("same set") == false)
                let packed = Model.packedState([("today", String(repeating: "🐙", count: 1999)), ("focus", "робота"), ("recent activity", recent), ("recovery", "kite")])
                check("long state keeps whole feedback fields and constraints under the helper cap",
                      packed.utf16.count <= 4000 && packed.contains(recent) && packed.contains("робота") && packed.contains("omitted fields: 1"))
                // What it has not played today: from when the record began, by whole days, and older saved characters still open.
                do {
                    var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
                    let day = 86400.0, coffeeAt = t0 + 3 * day
                    var b = Boredom()
                    let empty = b.unplayed(["kite"], now: t0, calendar: c)
                    b.pass("yoyo", seconds: 0, tied: false, now: t0); b.pass("tower", seconds: 0, tied: false, now: t0 + day); b.pass("coffee", seconds: 0, tied: false, now: coffeeAt)
                    let said = b.unplayed(["coffee", "kite", "juggling", "tower", "yoyo"], now: coffeeAt, calendar: c)
                    check("pastimes not played lately are told, never played first, then longest ago",
                          empty == nil && ["juggling, kite", "kite, juggling"].contains { said == "not once since this record began (3 days ago): \($0); last played: yoyo 3 days ago, tower 2 days ago" })
                    let orders = (0..<20).map { b.unplayed(["kite", "juggling", "book"], now: coffeeAt + Double($0) * day, calendar: c)?.components(separatedBy: "): ").last }
                    check("those never played come in an order of the day: another on other days, the same all day",
                          Set(orders).count > 1 && b.unplayed(["book", "kite", "juggling"], now: coffeeAt + 3600, calendar: c) == b.unplayed(["kite", "juggling", "book"], now: coffeeAt, calendar: c))
                    check("with all played today, nothing is told", b.unplayed(["coffee"], now: coffeeAt, calendar: c) == nil)
                    var old = Boredom(); old.scenes = ["kite": .init(level: 0.5, stopped: t0)]
                    var json = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(old))) as? [String: Any] ?? [:]; json["lastPlayed"] = nil; json["playedSince"] = nil
                    var read = (try? JSONSerialization.data(withJSONObject: json)).flatMap { try? JSONDecoder().decode(Boredom.self, from: $0) }
                    read?.pass("coffee", seconds: 0, tied: false, now: t0 + day)
                    check("a character saved before this record opens, and keeps what it knew", read?.unplayed(["kite", "coffee"], now: t0 + day, calendar: c) == "last played: kite yesterday")
                }
                do {    // A scene whose own name has a capital: a look's answer comes in small letters, and the body plays it.
                    giveTestPastimes()
                    var listed = CharacterPack.listedCharacters()
                    if let i = listed.firstIndex(where: { $0["id"] as? String == "octopus" }), var said = listed[i]["said"] as? [[String: Any]] { said.append(["name": "jumpRope", "about": "jumps a rope", "when": "", "seconds": 6]); listed[i]["said"] = said }
                    CharacterPack.setScripted(listed)
                    let j = Model(); j.testSend = { _ in }
                    j.applyLook(["id": j.aroundId, "kinds": ["own"], "then": ["jumprope"], "lasts": ["jumprope": 5], "while": ["jumprope": "sound"]], now: t0)
                    check("a scene with a capital in its name is found, with its minutes and its tie", j.drift == ["jumpRope"] && j.driftLasts == ["jumpRope": 5] && j.driftWhile == ["jumpRope": "sound"])
                    j.drift = ["jumprope"]; j.keepBody()
                    let again = Model(); again.testSend = { _ in }; again.restoreBody(now: t0)
                    check("a scene kept in small letters comes back by its own name, and the log knows it", again.drift == ["jumpRope"] && again.logName("jumprope") == "jumpRope")
                    again.driftWhile = [:]; again.nextPastime = t0; again.passTime(now: t0.addingTimeInterval(1))
                    check("the body plays it", again.pastime?.name == "jumpRope")
                    giveTestPastimes()
                }
                // The formula.
                var b = Boredom()
                b.pass("kite", seconds: 0, tied: false, now: t0); b.pass("kite", seconds: 600, tied: false, now: t0 + 600)
                check("it grows 1.5% a minute while a scene plays", near(b.level("kite", now: t0 + 600), 0.15))
                b.pass("kite", seconds: 600, tied: true, now: t0 + 1200)
                check("while a fact it is tied to holds, four times slower", near(b.level("kite", now: t0 + 1200), 0.1875))
                b.pass("coffee", seconds: 60, tied: false, now: t0 + 1260)
                let stop = t0 + 1260
                check("once it stops it fades as B0 · (1 − (t / recover)²), and is gone after recover",
                      near(b.level("kite", now: stop), 0.1875) && near(b.level("kite", now: stop + 180 * 60), 0.140625) && b.level("kite", now: stop + 360 * 60) == 0)
                check("the scene that took over grows from where it was", near(b.level("coffee", now: stop), 0.015))
                b.pass("coffee", seconds: 1e6, tied: false, now: stop + 1e6)
                check("it is never more than 1, and a scene gone back to nothing is forgotten", b.level("coffee", now: stop + 1e6) == 1 && b.scenes["kite"] == nil)
                b.pass("kite", seconds: 0, tied: false, now: stop + 1e6)
                check("a scene played again after it was forgotten begins fresh", b.level("kite", now: stop + 1e6) == 0 && b.text(now: stop + 1e6) == "coffee 100%")
                var kept = Boredom(); kept.pass("kite", seconds: 0, tied: false, now: t0); kept.played("paper boat", seconds: 120, now: t0)
                check("a scene it drew tires by each time it plays, and the scene playing goes on", near(kept.level("paper boat", now: t0), 0.03) && kept.playing == "kite" && kept.scenes["paper boat"]?.stopped == t0)
                // The user's touches and the daily tuning.
                var d = Boredom(); d.newDay("2027-01-01")
                d.began(bored: true, now: t0)
                let afterBored = d.touched("shook", scene: "kite", ran: 1, now: t0 + 60)
                d.began(bored: false, now: t0 + 600)
                let afterRound = d.touched("shook", scene: "kite", ran: 1, now: t0 + 660)
                let long = d.touched("shook", scene: "kite", ran: 75, now: t0 + 5000)
                _ = d.touched("shook", scene: "kite", ran: 90, now: t0 + 6000)
                let plain = d.touched("shook", scene: "tea", ran: 10, now: t0 + 7000), stroke = d.touched("stroked", scene: "dancing", ran: 5, now: t0 + 8000)
                check("a shake says what it came after: a change boredom made, a scene just begun otherwise, a long run",
                      afterBored.contains("tired of the scene before") && afterRound == " just after your body began kite" && long.contains("75 min in a row") && plain == " while you played tea" && stroke == " while you played dancing")
                check("CHAR-126 only a shake about the scene itself counts against it",
                      d.shakes == .init(long: 2, afterBored: 1, afterRound: 1) && d.touches["tea"] == -1
                      && d.touchesText()?.contains("tea -1.0") == true)
                var affection = Boredom()
                affection.newDay("day 0")
                _ = affection.touched("stroked", scene: "knitting", ran: 1, now: t0)
                check("CHAR-126 a stroke counts as affection for the scene, never as a rejection",
                      affection.touches["knitting"] == 1 && affection.touchesText() == "knitting +1.0")
                for day in 1...90 { affection.newDay("day \(day)") }
                check("CHAR-126 a single pet does not leave a permanent favourite", affection.touchesText() == nil)
                d.newDay("2027-01-01")
                check("the same day again changes nothing", d.grow == Boredom.startGrow && d.shakes.long == 2)
                d.newDay("2027-01-02")
                check("once a day: more shakes in long runs make it tire sooner and rest longer; touches fade; the day's shakes are cleared",
                      near(d.grow, 0.01575) && near(d.recover, 378) && near(d.touches["tea"] ?? 0, -0.95) && d.shakes == .init())
                var e = Boredom(); e.grow = 0.029; e.recover = 700; e.newDay("a"); e.shakes.long = 5; e.newDay("b")
                var f = Boredom(); f.recover = 130; f.newDay("a"); f.shakes.afterBored = 3; f.newDay("b")
                check("within its borders, at most 15% a day", e.grow == 0.03 && e.recover == 720 && near(f.grow, 0.01275) && f.recover == 120)
                var g = Boredom(); g.newDay("a"); g.shakes.afterRound = 4; g.newDay("b")
                check("shakes after its set went round leave the formula alone (they are its looks' to weigh)", g.grow == Boredom.startGrow && g.recover == Boredom.startRecover)
                var tired = Boredom()
                tired.scenes["kite"] = .init(level: 1, stopped: t0)
                check("recovery reflects the actual threshold", tired.unavailable(["kite"], now: t0)?.contains("114 min") == true
                      && tired.unavailable(["kite"], now: t0 + 114 * 60) == nil)
                // Kept on disk for each character.
                Model.boredomOnDisk = true
                var k = Boredom(); k.pass("kite", seconds: 0, tied: false, now: t0); k.pass("kite", seconds: 300, tied: false, now: t0); k.grow = 0.02; k.save("test-boredom", now: t0)
                let back = Boredom.load("test-boredom", now: t0.addingTimeInterval(7200))
                check("kept across a restart, for each character; what played until then has rested since it was kept",
                      back.history.summary(for: nil, now: t0)?.contains("kite 5 min") == true && back.grow == 0.02 && back.playing == nil && back.scenes["kite"]?.stopped == t0 && near(back.level("kite", now: t0.addingTimeInterval(180 * 60)), 0.05625)
                      && Boredom.load("test-other").scenes.isEmpty)
                try? FileManager.default.removeItem(at: Boredom.file("test-boredom"))
                Model.boredomOnDisk = false
                // The body: a scene tired out hands over at the end of its round; a set tired out asks for a look, once.
                giveTestPastimes()
                var sent: [[String: Any]] = []
                let m = Model(); m.testSend = { sent.append($0) }; m.reduceMotion = { false }
                // From the next noon: the steps below span over an hour, and crossing midnight would start a new day (shakes cleared).
                let noon = Calendar.current.nextDate(after: m.startedAt, matching: DateComponents(hour: 12), matchingPolicy: .nextTime)!
                let t = noon.addingTimeInterval(60)
                m.applyLook(["id": m.aroundId, "kinds": ["own"], "then": ["kite", "coffee"], "rest": 30, "while": ["kite": "sound", "coffee": "music"]], now: t)
                check("while=: only facts the app senses, for scenes of its set", m.driftWhile == ["kite": "sound"] && m.lookDone.last?.contains("kite (tied to sound)") == true)
                // This test needs both scenes available. A sound-linked scene requires confirmed output.
                m.soundSince = t.addingTimeInterval(-Model.soundSteady)
                m.lastPastime = "coffee"; m.nextPastime = t; m.passTime(now: t)
                let first = m.pastime?.name ?? ""
                m.syncBoredom(); m.boredom.pass(first, seconds: 0, tied: false, now: t); m.boredom.scenes[first]?.level = 1
                var at = (m.pastime?.until ?? t).addingTimeInterval(0.01); m.passTime(now: at)
                let other = first == "kite" ? "coffee" : "kite"
                check("a scene tired out stops at the end of its round and the next of its set follows at once, with no rest",
                      m.pastime?.name == other && m.pastime?.began == at && m.boredom.changedBored)
                m.boredom.pass(other, seconds: 0, tied: false, now: at); m.boredom.scenes[other]?.level = 1
                at = (m.pastime?.until ?? at).addingTimeInterval(0.01); m.passTime(now: at)
                let rests = m.pastime == nil && m.boredAsked
                m.watchAround(now: at.addingTimeInterval(1))
                let look = sent.last { $0["type"] as? String == "around" }
                check("its whole set tired out: its body rests and a look comes, which no skip holds",
                      rests && (look?["kinds"] as? [String])?.contains("bored") == true && Model.unskippable.contains("bored"))
                sent = []; m.passTime(now: at.addingTimeInterval(70)); m.passTime(now: at.addingTimeInterval(140)); m.watchAround(now: at.addingTimeInterval(141))
                check("asked once for the set: no look again until a look chooses", !sent.contains { ($0["kinds"] as? [String])?.contains("bored") == true })
                m.applyLook(["id": m.aroundId, "kinds": ["bored"], "then": ["kite", "coffee"], "rest": 30, "while": ["kite": "sound"]], now: at.addingTimeInterval(142))
                sent = []; m.passTime(now: at.addingTimeInterval(210)); m.watchAround(now: at.addingTimeInterval(211))
                check("the same set chosen again, still tired out: no new bored look", !m.boredAsked && !sent.contains { ($0["kinds"] as? [String])?.contains("bored") == true })
                m.applyLook(["id": m.aroundId, "then": ["coffee", "kite"], "while": ["kite": "sound"]], now: at + 212)
                m.passTime(now: at + 280)
                let repeated = m.aroundText(now: at + 280)
                check("reordering exhausted scenes keeps the single bored wake and tells the next look why",
                      !m.boredAsked && repeated.contains("same set chosen 3 times") && repeated.contains("too tired to start again"))
                let state = m.aroundState(now: at.addingTimeInterval(141))
                check("its looks see each tired scene, the rate, and the set with its ties",
                      ["coffee 100%", "kite 100%"].allSatisfy { state.first { $0.key == "boredom" }?.value.contains($0) == true } && state.first { $0.key == "boredom" }?.value.contains("grows 1.5% a minute") == true
                      && state.first { $0.key == "your then" }?.value.contains("kite while sound") == true)
                // A shake while a scene played says what it came after; a stroke counts for the scene.
                m.applyLook(["id": m.aroundId, "kinds": ["bored"], "then": ["snowman"], "rest": 0], now: at.addingTimeInterval(150))
                m.nextPastime = at.addingTimeInterval(150); m.passTime(now: at.addingTimeInterval(150))
                let began = m.pastime?.began ?? at
                m.chase = nil; m.hiding = nil; m.leftAt = nil
                m.boredom.pass("snowman", seconds: 3960, tied: false, now: began.addingTimeInterval(4000))      // played 66 min, as sensed
                m.shaken(now: began.addingTimeInterval(4000))
                m.shakeUntil = .distantPast
                m.watchAround(now: began.addingTimeInterval(4001 + Model.dizzyTime))
                let shook = (m.aroundPending.map(\.text) + sent.compactMap { $0["change"] as? String }).joined(separator: "; ")      // sent, or waiting for a look
                check("playing with an old idle scene does not teach disapproval", !shook.contains("the user shook you") && m.boredom.shakes.long == 0)
                // A new scene drawn by its looks: at most once a day.
                let n = Model(); n.testSend = { _ in }; n.reduceMotion = { false }
                let later = n.startedAt.addingTimeInterval(60)
                n.syncBoredom(); n.boredom.lastDrawn = later.addingTimeInterval(-3600)
                n.applyLook(["id": n.aroundId, "kinds": ["own"], "scene": "new", "what": "a paper boat"], now: later)
                let refused = n.sceneRefused
                n.boredom.lastDrawn = later.addingTimeInterval(-8 * 24 * 3600)
                n.applyLook(["id": n.aroundId, "kinds": ["own"], "scene": "new", "what": "a paper boat"], now: later.addingTimeInterval(1))
                check("its looks draw a new scene at most once a day, and the state says when the next may be",
                      refused?.contains("at most once a day") == true && n.boredom.drawingResult == .pending
                      && n.scenesText(now: later.addingTimeInterval(2)).contains("you may draw a new one again in 23 h"))
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }
}
