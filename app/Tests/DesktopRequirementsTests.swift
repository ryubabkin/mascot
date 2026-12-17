// These cases exercise the actual model even when a window server is unavailable.
// Never inspect the user's display or create a visible overlay.
import AppKit
import Combine

extension SelfTests {
    static func preferences(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-preferences" else { return }
        let d = UserDefaults.standard
        d.setVolatileDomain(["speak": false], forName: UserDefaults.argumentDomain)
        let keys = ["character", "speechSpeeds", "speechSpeed", "wake", "dailyTokens", "callKey"]
        let saved = keys.map { ($0, d.object(forKey: $0)) }
        d.removeObject(forKey: "speechSpeeds"); d.set(1.1, forKey: "speechSpeed")
        d.set(true, forKey: "wake")
        d.set(500_000, forKey: "dailyTokens")
        d.set(CallKey.rightOption.rawValue, forKey: "callKey")
        let model = Model()
        model.testSend = { _ in }
        var wrong = 0
        func check(_ what: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", what)
            if !ok { wrong += 1 }
        }
        check("CORE-024 an unset voice speed inherits the existing preference", Speaker.speed(of: "octopus") == 1.1)
        Speaker.setSpeed(1.3, of: "octopus"); Speaker.setSpeed(0.9, of: "alpaca")
        for (id, speed) in [("octopus", 1.3), ("alpaca", 0.9), ("octopus", 1.3)] {
            d.set(id, forKey: "character")
            model.characterChanged()
            check("CORE-024 \(id) restores its own speaking speed", CharacterPack.chosen.id == id && Speaker.speed == speed)
            check("CORE-024 \(id) preserves global choices in both existing and new models",
                  CallKey.chosen == .rightOption && model.wakeEnabled && Model().wakeEnabled && Model.dailyTokens == 500_000)
        }
        model.engine = "cloud"
        var requests: [[String: Any]] = []
        model.testSend = { if $0["type"] as? String == "user" { requests.append($0) } }
        let originalTurn = model.turn
        model.askOnce("First question", notes: ["One approved line"], openedAt: originalTurn)
        check("TOOL-123 only reviewed lines accompany the current question", requests.count == 1 &&
              requests.first?["onceNotes"] as? [String] == ["One approved line"] && requests.first?["private"] as? Bool == true)
        model.finish()
        model.askOnce("Stale question", notes: ["One approved line"], openedAt: originalTurn)
        check("TOOL-123 previous consent expires on a new turn", requests.count == 1)
        model.askOnce("Another question", notes: [], openedAt: model.turn)
        check("TOOL-123 without history sends no entries", requests.count == 2 && requests.last?["onceNotes"] as? [String] == [])
        model.finish()
        model.engine = "local"
        model.heldUnasked = ["local held private fact"]
        model.lookDone = ["local look private fact"]
        model.hidingNews = ["local hiding private fact"]
        model.use("cloud")
        model.deliverRequest("An unrelated question", canHold: false)
        check("TOOL-123 engine switches drop pending local context from the outgoing request",
              requests.count == 3 && (requests.last?["held"] as? [String]) == []
                  && (requests.last?["looks"] as? [String]) == [])
        for (key, value) in saved { d.set(value, forKey: key) }
        print("failures:", wrong)
        exit(wrong == 0 ? 0 : 1)
    }

    static func sharing(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-sharing" else { return }
        UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "quietFrom": 0,
            "quietTo": 0, "urgentAppear": true], forName: UserDefaults.argumentDomain)
        var wrong = 0
        func check(_ what: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", what)
            if !ok { wrong += 1 }
        }
        let model = Model(), start = Date()
        model.testSend = { _ in }
        var shared = false
        model.screenShared = { shared }
        model.screenAreas = { [CGRect(x: 0, y: 0, width: 1000, height: 800)] }
        model.watchSharing(now: start)
        check("CHAR-064 private desktop initially visible", !model.presenting && BoardWall.shown)
        // Its own picture (a look, a glance, a drawing's window check) is a watcher too, but not a shared screen.
        ScreenWatch.noteOwn(until: start + 1)
        shared = true
        model.watchSharing(now: start + 0.5)
        check("its own capture does not hide it", !model.presenting && !model.sharedHolds)
        shared = false
        model.watchSharing(now: start + 1.5)
        let mark = Mark(kind: .cross, points: [CGPoint(x: 0.2, y: 0.2)])
        model.whiteboard.add([mark], on: model.screenAreas()[0], front: nil)
        check("Visible marks make cleanup target the drawing", model.status(now: start)["drawing"] != nil)
        shared = true
        model.watchSharing(now: start + 2)
        check("CHAR-064 first detected capture hides Buddy, stickers and drawings",
              model.presenting && !BoardWall.shown && model.whiteboard.hidden)
        check("Hidden marks are retained without making cleanup target the drawing",
              !model.whiteboard.showing.isEmpty && model.status(now: start + 2)["drawing"] == nil)
        model.wake(now: start + 3)
        model.summon(now: start + 3)
        model.summonTyping(now: start + 3)
        check("CHAR-064 wake, summon and typing cannot reveal overlays", model.presenting)
        model.cancelTyping()
        model.watchSharing(now: start + 6)
        check("CHAR-064 sustained sharing hides Buddy and stickers",
              model.presenting && !BoardWall.shown && model.holdingAlerts)
        check("CHAR-064 sharing hides Buddy by default", model.hideBuddyWhileSharing && model.buddyHidden)
        defer { UserDefaults.standard.removeObject(forKey: "hideBuddyWhileSharing") }
        model.reduceMotion = { false }
        model.hideBuddyWhileSharing = false
        model.text = "Demo"
        check("CHAR-064 demo preference persists and allows direct replies and gestures",
              UserDefaults.standard.object(forKey: "hideBuddyWhileSharing") as? Bool == false &&
              !model.buddyHidden && model.showsCloud && model.movesForUser)
        check("CHAR-064 a demo still holds alerts, autonomous motion, stickers and drawings",
              model.presenting && model.holdingAlerts && !model.mayMove && !BoardWall.shown && model.whiteboard.hidden)
        model.hideBuddyWhileSharing = true
        check("CHAR-064 restoring privacy immediately hides an open reply", model.buddyHidden && !model.showsCloud)
        model.text = ""
        check("CHAR-066 no private display available for an urgent alert",
              model.urgentGate(now: start + 6).held != nil)
        model.awake = true
        model.watchSharing(now: start + 6.5)
        check("CHAR-064 a wake state cannot reveal Buddy on the only shared display",
              model.presenting && !BoardWall.shown)
        model.awake = false
        model.approvals = [Approval(id: 1, tool: "open_link", detail: "x", sessionRule: "", subagent: false, unsandboxed: false)]
        model.watchSharing(now: start + 7)
        check("CHAR-064 a pending approval stays private until a display is available",
              model.presenting && !BoardWall.shown && model.approvals.count == 1)
        model.approvals = []
        model.watchSharing(now: start + 7.5)
        check("CHAR-064 idle after interaction remains hidden", model.presenting && !BoardWall.shown)
        // An alert already in flight must also stay off the shared display.
        model.text = "Reminder"; model.urgent = true
        model.hideBuddyWhileSharing = false
        model.watchSharing(now: start + 8)
        check("CHAR-064 a demo hides an in-flight urgent message", !model.buddyHidden && !model.showsCloud)
        model.hideBuddyWhileSharing = true
        check("CHAR-064 CHAR-066 urgency cannot expose the shared desktop",
              model.presenting && !BoardWall.shown && model.unaskedHold(now: start + 8) != nil)
        shared = false
        model.watchSharing(now: start + 10)
        check("A brief gap in capture does not restore overlays", model.presenting)
        shared = true
        model.watchSharing(now: start + 11)
        shared = false
        model.watchSharing(now: start + 12)
        model.watchSharing(now: start + 14)
        check("CHAR-064 normal visibility returns after sharing",
              !model.presenting && BoardWall.shown && !model.whiteboard.hidden && model.urgentGate(now: start + 14).held == nil)
        model.clicked()
        check("CHAR-066 one click dismisses the private alert", !model.urgent && model.text.isEmpty)
        model.urgent = true; model.text = ""; model.finish()
        check("an empty result leaves no alert", !model.urgent)
        print("failures:", wrong)
        exit(wrong == 0 ? 0 : 1)
    }

    static func wardrobe(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-wardrobe" else { return }
        var failures = 0
        func check(_ name: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", name)
            if !ok { failures += 1 }
        }
        let m = Model(), day = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        let defaults = UserDefaults.standard
        defaults.setVolatileDomain(["holidayCalendars": "test", "speak": false], forName: UserDefaults.argumentDomain)
        var calendar: [String]? = [], writes = 0
        m.holidaysOn = { _, ids in ids.contains("test") ? calendar : [] }
        m.engine = "cloud"; m.testSend = { if $0["type"] as? String == "write_worn" { writes += 1 } }
        let proposal: [String: Any] = ["wear": ["hat"], "wearNew": "a cap", "kinds": ["weather"]]
        m.changeWear(proposal, requested: false, now: day)
        check("ordinary weather cannot dress or commission", writes == 0 && m.outfit.things.isEmpty)
        calendar = ["Test"]
        m.changeWear(["wear": ["hat"]], requested: false, now: day)
        check("verified holiday", m.outfit.things == ["hat"])
        defaults.setVolatileDomain(["holidayCalendars": "", "speak": false], forName: UserDefaults.argumentDomain)
        m.refreshWardrobe(now: day)
        check("deselecting a calendar removes its outfit", m.outfit.things.isEmpty)
        defaults.setVolatileDomain(["holidayCalendars": "test", "speak": false], forName: UserDefaults.argumentDomain)
        m.changeWear(["wear": ["hat"]], requested: false, now: day)
        calendar = nil
        m.refreshWardrobe(now: day + 61)
        m.changeWear(proposal, requested: false, now: day + 62)
        check("denied calendar clears stale holiday", m.holidays.names.isEmpty && m.outfit.things.isEmpty && writes == 0)
        calendar = ["Test"]
        let late = tomorrow - 3610
        m.changeWear(["wear": ["hat"]], requested: false, now: late)
        m.wornMaking = (123, "cap", late, m.wearSource); m.wornFor = CharacterPack.chosen.id
        m.wornMade(["id": 123, "name": "cap"], now: tomorrow - 3590)
        check("midnight retires holiday wear and rejects a late result even on consecutive holidays", m.outfit.things.isEmpty && m.wornMaking == nil)
        calendar = nil; m.busy = true; m.turn += 1; m.lastRequest = "put on your hat"
        let stage: [String: Any] = ["wearrequest": m.lastRequest, "wear": ["hat"]]
        m.eventTurn = m.turn; m.take(stage: stage, now: day); m.eventTurn = nil
        m.overheardTurn = true; m.take(stage: stage, now: day); m.overheardTurn = false
        m.take(stage: ["wearrequest": "unrelated", "wear": ["hat"]], now: day)
        check("events, overheard words and invented requests cannot authorize wear", m.outfit.things.isEmpty)
        m.take(stage: stage, now: day)
        m.outfit = Outfit(); m.wearSource = ""; m.restoreWear(now: tomorrow)
        calendar = ["Test"]; m.changeWear(["wear": ["umbrella"]], requested: false, now: tomorrow)
        check("explicit choice survives restart and wins over a holiday", m.outfit.things == ["hat"] && m.wearSource == "requested")
        m.lastRequest = "wear a crown"
        m.take(stage: ["wearrequest": m.lastRequest, "wearNew": "a crown"], now: tomorrow)
        let pending = m.wornMaking?.id ?? -1
        m.lastRequest = "take it off"
        m.take(stage: ["wearrequest": m.lastRequest, "wear": [String]()], now: tomorrow)
        m.wornMade(["id": pending, "name": "crown"], now: tomorrow + 1)
        m.changeWear(proposal, requested: false, now: tomorrow + 2)
        check("a user removal overrides pending work and today's holiday", pending > 0 && writes == 1 && m.outfit.things.isEmpty)
        exit(failures == 0 ? 0 : 1)
    }

    static func rehearsal(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-rehearsal" else { return }
        Task { @MainActor in
            var failures = 0
            func check(_ name: String, _ ok: Bool) {
                print(ok ? "PASS" : "FAIL", name)
                if !ok { failures += 1 }
            }
            let display = CGRect(x: -1000, y: 0, width: 1000, height: 800)
            let second = CGRect(x: 0, y: 500, width: 800, height: 900)
            let start = CGPoint(x: -300, y: 100), end = CGPoint(x: 600, y: 1000)
            let route = Errands.route(from: start, to: end, screens: [display, second])
            check("offset screens use a reachable crossing", route == [CGPoint(x: 0, y: 650), end])
            check("no carrying across a display gap", Errands.route(from: start, to: end, screens: [display, second.offsetBy(dx: 20, dy: 0)]) == nil)
            let m = Model(), board = m.whiteboard
            m.testSend = { _ in }; m.reduceMotion = { false }; m.arrivedAt = .distantPast
            board.displays = { [(UInt32(1), display), (UInt32(2), second)] }
            var space: UInt64 = 1
            board.spaceMap = { [1: space, 2: 2] }
            let line = Mark(kind: .line, points: [CGPoint(x: 0.02, y: 0.35), CGPoint(x: 0.62, y: 0.5)])
            let tip = CGPoint(x: 76, y: 70)
            board.add([line], on: display, front: nil)
            let id = board.marks[0].id
            guard let first = board.stroke(id, tip: tip) else { print("FAIL missing route"); exit(1) }
            let edge = first.pose(0, mirrored: false)
            check("left edge turns the pencil, keeping exact contact", edge.mirrored && abs(edge.at.x - tip.x + 980) < 0.01)
            check("ink cannot advance if the pencil misses", !board.advance(first, to: 0.5, at: .zero, mirrored: false) && board.marks[0].progress == nil)
            let label = Mark(kind: .label, points: [CGPoint(x: 0.95, y: 0.5)], text: "Вітаю, Buddy")
            let box = label.labelBox(in: display.size)
            check("text reveal uses the fixed final layout", box.maxX <= 1000 && abs(label.contact(in: display.size, progress: 0.5).x - box.midX) < 0.01)
            let bad = Mark(kind: .circle, points: [CGPoint(x: 0, y: 0.2)])
            board.add([bad], on: display, front: nil)
            check("a circle crossing an edge is caught before first ink", board.stroke(board.marks[1].id, tip: tip) == nil)
            board.clear()
            let raw: [String: Any] = ["fps": 15, "seconds": 1, "penTip": [16.0, 4.0],
                "frames": Array(repeating: [["r", 16, 4, 1, 1, "#222222", 1] as [Any]], count: 15)]
            let key = CharacterPack.chosen.id + "/penning"
            m.films[key] = Film(raw); m.filmFresh.insert(key)
            var feet = CGPoint(x: -900, y: 450), worst = 0.0, samples = 0
            let runner = Errands(model: m, anchor: { feet }, move: { feet = $0 })
            var measured = 0.0
            let contact = board.$marks.sink { current in
                let point = feet
                guard m.errandMood == .penning, let mark = current.first, let p = mark.progress, p > measured, p < 1 else { return }
                measured = p
                let ink = mark.mark.contact(in: display.size, progress: p)
                worst = max(worst, hypot(point.x + (m.tracingMirrored ? -72 : 72) - display.minX - ink.x, point.y + 66 - display.maxY + ink.y))
                samples += 1
            }
            defer { contact.cancel() }
            m.drawMarks = { runner.draw($0, scene: $1, seconds: $2, begin: $3) }
            var bounds = CGRect(x: 20, y: 20, width: 700, height: 500)
            board.geometry = { _ in Whiteboard.Geometry(owner: 7, bounds: bounds) }
            m.drawOnScreen([line], on: display, act: ("none", 0)); board.follow(42)
            let deadline = Date() + 5
            while (board.marks.first?.progress ?? 0) < 0.2 && Date() < deadline { try? await Task.sleep(for: .milliseconds(10)) }
            let frozen = board.marks.first?.progress ?? 0
            bounds.origin.x += 300; board.checkWindow()
            try? await Task.sleep(for: .milliseconds(70))
            check("moving a window freezes ink during the new approach", frozen > 0 && frozen < 1 && board.marks.first?.progress == frozen)
            while !runner.idle && Date() < deadline { try? await Task.sleep(for: .milliseconds(16)) }
            check("rehearsed contact stays exact through release", worst < 0.01 && samples > 10 && board.marks.first?.progress == 1 && m.tracingPose == nil)
            board.clear(); m.drawOnScreen([line], on: display, act: ("none", 0))
            let beforeSwitch = feet
            space = 3; m.desktopChanged()
            try? await Task.sleep(for: .seconds(1.1))
            check("switching desktops never walks or draws on the new Space", feet == beforeSwitch && board.showing.isEmpty && board.marks.first?.since == nil)
            runner.stop(); space = 1; m.desktopChanged(); runner.resumeDrawing()
            check("Stop cannot resurrect an unfinished route", board.isEmpty && runner.idle)
            var frames = 0, direction = Set<Int>(), released = 0
            feet = CGPoint(x: -250, y: 300)
            let carry = Errands.Act(at: CGPoint(x: -780, y: 300), scene: "", seconds: 0, carrying: { p, dir in
                direction.insert(dir)
                let grip = StickerCarry.held(at: p, facing: dir)
                if abs(grip.midX - feet.x - CGFloat(dir) * 34) < 0.01 { frames += 1 }
            })
            _ = runner.join([carry], ended: { released += 1 })
            try? await Task.sleep(for: .milliseconds(140))
            runner.stop()
            try? await Task.sleep(for: .milliseconds(50))
            check("one grip across intermediate frames, released once on Stop", frames > 3 && direction.count == 1 && released == 1)
            exit(failures == 0 ? 0 : 1)
        }
        NSApplication.shared.run()
    }

    static func drawings(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-drawings" else { return }
        Task { @MainActor in
            var wrong = 0
            func check(_ what: String, _ ok: Bool) {
                print(ok ? "PASS" : "FAIL", what)
                if !ok { wrong += 1 }
            }
            let display = CGRect(x: 0, y: 0, width: 1000, height: 800)
            let mark = Mark(kind: .cross, points: [CGPoint(x: 0.2, y: 0.2)])
            let board = Whiteboard(), now = Date()
            board.add([mark], on: display, front: "com.example.notes")
            let ids = board.showing.map(\.id)
            board.checkWindow()
            check("CHAR-147 opening Buddy preserves the drawing", ids.count == 1 && board.showing.map(\.id) == ids)
            board.checkWindow()
            check("CHAR-147 switching apps preserves the same marks", board.showing.map(\.id) == ids)

            // Independent fixtures keep a lost drawing from causing cascading failures.
            let tracker = Model()
            var captures = 0
            tracker.lookAtScreen = { captures += 1; return nil }
            tracker.takeLook = { captures += 1; return nil }
            let w = tracker.whiteboard
            var bounds: CGRect? = CGRect(x: 100, y: 100, width: 400, height: 300)
            var reads = 0, owner = 1, space: UInt64 = 10
            w.displays = { [(UInt32(1), display)] }
            w.spaceMap = { [1: space] }
            w.geometry = { _ in reads += 1; return bounds.map { Whiteboard.Geometry(owner: owner, bounds: $0) } }
            for _ in 0..<1000 { w.checkWindow() }
            check("no geometry reads while unattached", reads == 0)
            w.add([mark], on: display, front: nil)
            let original = w.showing.map(\.id)
            w.follow(42)
            bounds = CGRect(x: 200, y: 180, width: 400, height: 300)
            w.checkWindow()
            let moved = w.marks.first?.mark.points.first ?? .zero
            check("CHAR-146 the mark follows the window with geometry alone", reads == 2 && abs(moved.x - 0.3) < 0.001 && abs(moved.y - 0.3) < 0.001)
            owner = 2; w.checkWindow()
            check("reused window ID detaches", !w.isFollowing)
            w.follow(42); bounds?.size.width = 500; w.checkWindow()
            check("resizing freezes the mark", !w.isFollowing && w.marks.first?.mark.points.first == moved)
            w.follow(42); space = 11; tracker.desktopChanged()
            check("another desktop never inherits an attachment or its marks", !w.isFollowing && w.showing.isEmpty)
            space = 10; tracker.desktopChanged()
            check("returning restores the original marks", original.count == 1 && w.showing.map(\.id) == original)
            w.follow(42); bounds = nil; w.checkWindow()
            check("CHAR-147 closing the source window preserves the drawing", !w.isFollowing && w.showing.count == 1)
            check("moves, Space switches and window loss request no screen pictures", captures == 0 && tracker.desktopRevision == 2)
            let other = display.offsetBy(dx: 1000, dy: 0)
            board.add([mark], on: other, front: nil)
            check("CHAR-147 drawing on a second display keeps the first mark", board.showing.map(\.display) == [display, other])
            let retained = board.showing.map(\.id)
            let declined = board.add(Array(repeating: mark, count: Mark.kept), on: other, front: nil)
            check("CHAR-147 capacity refuses new marks without evicting old marks",
                  declined == 2 && Array(board.showing.prefix(2).map(\.id)) == retained)
            board.setHidden(true)
            board.setHidden(false)
            check("CHAR-147 sharing recovery retains both display drawings", Array(board.showing.prefix(2).map(\.id)) == retained)
            board.wipe(Set(retained.prefix(1)), now: now)
            board.sweep(now: now + 1)
            check("CHAR-147 targeted erase leaves other marks alone", board.showing.first?.id == retained.last)
            let fill = Whiteboard()
            fill.displays = { [(id: UInt32(11), frame: display), (id: UInt32(12), frame: other)] }
            fill.add(Array(repeating: mark, count: Mark.kept), on: display, front: nil)
            let oldIDs = Set(fill.showing.map(\.id))
            let replacementDeclined = fill.add([mark], on: other, front: nil, replacing: oldIDs)
            fill.wipe(oldIDs, now: now)
            fill.sweep(now: now + 1)
            check("CHAR-147 full drawing accepts explicit replacement and retains the newly added mark",
                  replacementDeclined == 0 && fill.showing.count == 1 && fill.showing.first?.displayID == 12)
            fill.displays = { [(id: UInt32(11), frame: other), (id: UInt32(12), frame: display)] }
            check("CHAR-147 a display moving keeps the marks with its identity",
                  fill.screen == display && fill.showing.first?.displayID == 12)
            print("failures:", wrong)
            exit(wrong == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }
}
