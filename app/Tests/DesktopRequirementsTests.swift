// These cases exercise the actual model even when a window server is unavailable.
// Never inspect the user's display or create a visible overlay.
import AppKit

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
        model.watchSharing(now: start + 8)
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
            board.tick(now: now, front: Bundle.main.bundleIdentifier)
            check("CHAR-147 opening Buddy preserves the drawing", ids.count == 1 && board.showing.map(\.id) == ids)
            board.tick(now: now + 1, front: "com.example.other")
            check("CHAR-147 switching apps preserves the same marks", board.showing.map(\.id) == ids)

            // Independent fixtures keep a lost drawing from causing cascading failures.
            let w = Whiteboard()
            var bounds: CGRect? = CGRect(x: 100, y: 100, width: 400, height: 300)
            var shot = [UInt8](repeating: 100, count: 768), reads = 0
            w.windowBounds = { _ in bounds }
            w.windowPrint = { _ in reads += 1; return shot }
            w.add([mark], on: display, front: nil)
            let original = w.showing.map(\.id)
            w.follow(42)
            for _ in 0..<100 where reads == 0 { try? await Task.sleep(for: .milliseconds(10)) }
            bounds = CGRect(x: 200, y: 180, width: 400, height: 300)
            w.checkWindow()
            let moved = w.marks.first?.mark.points.first ?? .zero
            check("CHAR-146 the mark follows the window", abs(moved.x - 0.3) < 0.001 && abs(moved.y - 0.3) < 0.001)
            for _ in 0..<100 where reads < 2 { try? await Task.sleep(for: .milliseconds(10)) }
            shot = [UInt8](repeating: 160, count: 768)
            w.checkWindow()
            for _ in 0..<100 where reads < 3 { try? await Task.sleep(for: .milliseconds(10)) }
            check("CHAR-147 a changed page is not a cleanup request",
                  reads >= 3 && original.count == 1 && w.showing.map(\.id) == original)
            let closed = Whiteboard()
            closed.windowBounds = { _ in bounds }; closed.windowPrint = { _ in nil }
            closed.add([mark], on: display, front: nil)
            closed.follow(43); bounds = nil; closed.checkWindow()
            check("CHAR-147 closing the source window preserves the drawing", closed.showing.count == 1)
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
