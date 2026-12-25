import SwiftUI
import AppKit
import Combine
import WebKit
import EventKit

// Self-tests (The sticky-note board). Each is started by its own flag; see SelfTests.run.
@MainActor extension SelfTests {
    // "--selftest-board <png>": the four kinds of paper note, drawn to a picture to look at.
    static func boardPicture(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-board" {
            Task { @MainActor in
                let cards = [BoardCard(id: "a1", state: "new", title: "Call the bank", comment: "about the card limit", due: "2026-12-20", number: 7),
                             BoardCard(id: "b2", state: "active", title: "Quarterly report", comment: "numbers from Anna\ncheck the chart", colour: "green"),
                             BoardCard(id: "c3", state: "resolved", title: "Book the tickets", comment: "done, send to the team"),
                             BoardCard(id: "d4", state: "new", title: "Renew the passport", comment: "photos first", due: "2026-11-01", colour: "pink"),
                             BoardCard(id: "e5", state: "active", title: "Garden plan", comment: "seeds", colour: "blue"),
                             BoardCard(id: "f6", state: "active", title: "Read the contract", number: 9),
                             BoardCard(id: "g7", state: "resolved", title: "Send the long invoice to the accountant", comment: "paid on Monday\nreceipt filed", colour: "blue")]
                let sheet = HStack(spacing: 0) { ForEach(cards) { StickyNote(card: $0, today: "2026-12-02") } }.padding().background(Color(red: 0.25, green: 0.35, blue: 0.5))
                let r = ImageRenderer(content: sheet); r.scale = 2
                guard let cg = r.cgImage, let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) else { print("failures: 1"); exit(1) }
                do { try png.write(to: URL(fileURLWithPath: args[2])) }
                catch { print("FAIL board image write", error); exit(1) }
                print("failures: 0"); exit(0)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-sticker-carry": a board tool's change acted out with the note itself, on the real
    // desktop with the test's own board: a new sticker carried in blank and written, a changed one written over, a moved
    // one carried to its new column, a removed one carried away; one no act claims just shows; however an errand ends,
    // the note ends as the board has it.
    static func stickerCarry(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-sticker-carry" {
            setvbuf(stdout, nil, _IOLBF, 0)
            NSApplication.shared.setActivationPolicy(.accessory)
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["boardShown": true], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                guard let file = BoardWall.file, ProcessInfo.processInfo.environment["CA_USER_FOLDER"] != nil else { print("needs check.sh's notes folder"); exit(1) }
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                func board(_ text: String) { try? text.write(to: file, atomically: true, encoding: .utf8) }
                // Every spot covered by another app's window: the acts go on all the same.
                let wall = BoardWall(); wall.inView = { _ in false }; wall.onHomeNow = { true }
                final class Spot { var p = NSPoint(x: 300, y: 200) }
                let model = Model(); model.testSend = { _ in }; model.userPresent = { true }; model.reduceMotion = { false }; model.arrivedAt = .distantPast
                let ink: [String: Any] = ["fps": 15, "seconds": 1, "penTip": [16.0, 4.0],
                    "frames": Array(repeating: [["r", 15.75, 3.75, 0.5, 0.5, "#222222", 1] as [Any]], count: 15)]
                let key = CharacterPack.chosen.id + "/penning"
                model.films[key] = Film(ink); model.filmFresh.insert(key)
                var stepping = ink
                stepping["frames"] = (0..<15).map { i in
                    [["r", i % 4, 7, 1, 1, "#884400", 1] as [Any], ["r", 15.75, 3.75, 0.5, 0.5, "#222222", 1]]
                }
                model.films[key + " stride=1"] = Film(stepping); model.filmFresh.insert(key + " stride=1")
                var hold = false, phases = Set<Int>()
                let feet = Spot(), legs = Errands(model: model, anchor: { feet.p }, move: { point in
                    if let frame = model.tracingPose, frame.count == 2 { phases.insert(Int(frame[0].box.minX) % 2) }
                    if !hold { feet.p = point }
                })
                legs.length = { _ in 0.6 }
                let screenOf: (NSRect) -> NSRect = { note in Errands.usable(for: note) ?? .zero }
                var gripReports = [[String: Any]]()
                var endings = 0
                // As the window does: the change claimed, its acts, and the note let go however the errand ends.
                @MainActor func act(_ id: String, seconds: Double = 0.6, writing: Double = 0.6) -> StickerCarry? {
                    wall.refresh()
                    guard let change = wall.claim(id) else { return nil }
                    let carry = StickerCarry(id: id, change: change, board: wall, screen: screenOf, stands: { (feet.p, model.walkDir) })
                    carry.onContact = { gripReports.append($0) }
                    let acts = carry.acts(scene: "penning", seconds: seconds, writing: writing)
                    guard legs.whyStays(asked: false, change: true) == nil else { carry.finish(); return carry }       // as the window does: it may not act now
                    if let before = legs.join(acts, ended: { endings += 1; carry.ended() }, began: { carry.begin() }), before > 0 { carry.wait() }
                    return carry
                }
                func same(_ a: NSRect?, _ b: NSRect?) -> Bool { guard let a, let b else { return false }; return abs(a.minX - b.minX) < 1 && abs(a.minY - b.minY) < 1 && a.size == b.size }      // windows sit on whole points
                @MainActor func waitDone() async { let t = Date(); while (!legs.idle || !wall.carried.isEmpty) && Date().timeIntervalSince(t) < 6 { try? await Task.sleep(for: .milliseconds(30)) } }

                board("## New\n\n- [ ] Call the bank ^aaaa1\n")
                let added = act("aaaa1")
                try? await Task.sleep(for: .milliseconds(150))
                let held = NSApp.windows.first { $0.isVisible && $0.level.rawValue == NSWindow.Level.statusBar.rawValue - 1 }
                let inHands = held.map { abs($0.frame.width - BoardWall.window.width * StickerCarry.held) < 1 && abs($0.frame.midX - (feet.p.x + Double(model.walkDir) * 34)) < 2 } ?? false
                var newWriting = false, newWrittenAbove = false
                for _ in 0..<100 where !newWriting { try? await Task.sleep(for: .milliseconds(20)); newWriting = held.map { !($0.contentView is DraggablePicture) && $0.contentView?.subviews.count == 2 } ?? false
                    if newWriting { newWrittenAbove = held?.level.rawValue == NSWindow.Level.statusBar.rawValue - 1 } }
                var contact = false, frozen = false
                for _ in 0..<100 {
                    try? await Task.sleep(for: .milliseconds(15))
                    guard let panel = held, let clip = panel.contentView?.subviews.last, let tool = model.heldTool,
                          let tip = tool.tip, clip.frame.minX > 10, clip.frame.minX < panel.frame.width - 10 else { continue }
                    let edge = clip.frame.minX
                    contact = tool.kind == .pencil && abs(feet.p.x + (tool.left ? -tip.x : tip.x) - panel.frame.minX - edge) < 0.01
                    hold = true
                    try? await Task.sleep(for: .milliseconds(130))
                    frozen = clip.frame.minX == edge && model.tracingPose == tool.pose
                    hold = false
                    break
                }
                check("sticker reveal follows the actual pencil and freezes with the body", contact && frozen)
                await waitDone()
                print("Sticker grip summary", gripReports)
                check("one contact summary covers the panel's trip",
                      gripReports.count == 1 && (gripReports.first?["samples"] as? Int ?? 0) > 1 &&
                      gripReports.first?["misses"] as? Int == 0)
                check("the sticker writer takes both steps while the pencil reveals the text", phases == [0, 1])
                let placed = wall.places["aaaa1"].map { NSRect(x: $0[0], y: $0[1], width: BoardWall.window.width, height: BoardWall.window.height) }
                let down = held.map { same($0.frame, placed) && $0.level == BoardWall.level && $0.contentView is DraggablePicture && $0.alphaValue == 1 } ?? false
                check("a new sticker comes small in its hands, raised above the windows, and moves with it", added?.kind == .added && inHands)
                check("then it is put in its place, written above the other windows, and is the board's again: full size, on the desktop, as the board has it", down && newWriting && newWrittenAbove && wall.carried.isEmpty && endings == 1)

                board("## New\n\n- [ ] Call the bank about the loan ^aaaa1\n")
                let changed = act("aaaa1")
                var writing = false, writtenAbove = false
                for _ in 0..<60 where !writing { try? await Task.sleep(for: .milliseconds(30)); writing = held.map { !($0.contentView is DraggablePicture) && $0.contentView?.subviews.count == 2 } ?? false
                    if writing { writtenAbove = held?.level.rawValue == NSWindow.Level.statusBar.rawValue - 1 } }
                await waitDone()
                check("a changed sticker is written over where it is, above the other windows: the new words show from the left as the old give way", changed?.kind == .changed && writing && writtenAbove
                      && held.map { same($0.frame, placed) && $0.contentView is DraggablePicture } ?? false && endings == 2)

                board("## New\n\n## In progress\n\n- [ ] Call the bank about the loan ^aaaa1\n")
                let moved = act("aaaa1")
                var carried = false
                for _ in 0..<80 where !carried { try? await Task.sleep(for: .milliseconds(30)); carried = held.map { $0.frame.width < BoardWall.window.width } ?? false }
                await waitDone()
                let newPlace = wall.places["aaaa1"].map { NSRect(x: $0[0], y: $0[1], width: BoardWall.window.width, height: BoardWall.window.height) }
                check("a sticker moved to another column is picked up, carried there, put down and written", moved?.kind == .moved && carried && !same(newPlace, placed)
                      && held.map { same($0.frame, newPlace) && $0.level == BoardWall.level } ?? false && endings == 3)

                board("## New\n\n- [ ] Book tickets ^bbbb2\n")
                let removed = act("aaaa1")
                let stillUp = (held?.isVisible ?? false) && held?.level.rawValue == NSWindow.Level.statusBar.rawValue - 1
                await waitDone()
                check("a removed sticker stays up for its act, above the other windows, is carried to the screen's edge and goes", removed?.kind == .removed && stillUp
                      && !(held?.isVisible ?? true) && held?.alphaValue == 1 && endings == 4)

                // Cut short, quiet, twice, or changed and then taken off in one turn: it still ends as the board has it.
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Water plants ^cccc3\n"); _ = act("cccc3"); await waitDone()
                let spotC = wall.places["cccc3"].map(BoardWall.rect)
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Water the plants ^cccc3\n")
                let cut = act("cccc3"); legs.stop(); await waitDone()
                let cutPanel = cut?.change.panel
                check("cut short before it writes, the note is drawn again as the board has it, in its place", cut?.kind == .changed && wall.carried.isEmpty
                      && cutPanel.map { $0.contentView is DraggablePicture && $0.contentView !== cut?.change.before && same($0.frame, spotC) && $0.level == BoardWall.level } ?? false)
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Water all the plants ^cccc3\n")
                let quiet = act("cccc3", seconds: 0, writing: 0.8); var quietWriting = false
                for _ in 0..<20 where !quietWriting { try? await Task.sleep(for: .milliseconds(30)); quietWriting = cutPanel.map { !($0.contentView is DraggablePicture) } ?? false }
                try? await Task.sleep(for: .milliseconds(300)); let stillWriting = cutPanel.map { !($0.contentView is DraggablePicture) } ?? false
                await waitDone()
                check("with no scene to play, it still writes, for the writing's own time", quiet?.kind == .changed && quietWriting && stillWriting)
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Water the garden ^cccc3\n"); let one = act("cccc3")
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Water the whole garden ^cccc3\n"); let two = act("cccc3")
                await waitDone()
                check("two changes to one note in a turn: the second is acted out too, and it ends as the board has it", one != nil && two?.kind == .changed && wall.carried.isEmpty
                      && cutPanel.map { $0.contentView is DraggablePicture && same($0.frame, spotC) } ?? false)
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Water the garden today ^cccc3\n"); _ = act("cccc3")
                board("## New\n\n- [ ] Book tickets ^bbbb2\n"); let gone = act("cccc3")
                await waitDone()
                check("changed and then taken off in one turn: it is carried away and stays gone", gone?.kind == .removed && !(gone?.change.panel.isVisible ?? true)
                      && wall.places["cccc3"] == nil && wall.carried.isEmpty)
                if let panel = gone?.change.panel {
                    NotificationCenter.default.post(name: NSWindow.didMoveNotification, object: panel)
                }
                check("a delayed move from a retired panel never restores its place", gone?.completed == true && wall.places["cccc3"] == nil)
                check("physical completion distinguishes writing from an interrupted edit", changed?.completed == true && cut?.completed == false)
                if !(wall.places["cccc3"] == nil && wall.carried.isEmpty) { print("   left:", gone?.kind as Any, gone?.change.panel.isVisible as Any, wall.places["cccc3"] as Any, wall.carried.keys.sorted(), legs.idle) }

                // Several stickers in one answer: each is seen to in turn, and one waiting shows as it was until then.
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Pay rent ^dddd4\n"); _ = act("dddd4"); await waitDone()
                board("## New\n\n- [ ] Book train tickets ^bbbb2\n- [ ] Pay the rent ^dddd4\n")
                let a = act("bbbb2"), b = act("dddd4")
                let aPanel = a?.change.panel, bPanel = b?.change.panel
                let bothHeld = wall.carried["bbbb2"] != nil && wall.carried["dddd4"] != nil
                @MainActor func written(_ p: NSPanel?, _ c: StickerCarry?) -> Bool { p.map { !($0.contentView is DraggablePicture) && $0.contentView !== c?.change.before } ?? false }
                var aWriting = false, bWaits = false, bWriting = false
                for _ in 0..<200 where !aWriting { try? await Task.sleep(for: .milliseconds(15)); aWriting = written(aPanel, a); if aWriting { bWaits = bPanel?.contentView === b?.change.before } }
                for _ in 0..<200 where !bWriting { try? await Task.sleep(for: .milliseconds(15)); bWriting = written(bPanel, b) }
                await waitDone()
                check("two stickers changed in one answer: the second shows as it was while the first is written, then is written itself",
                      a?.kind == .changed && b?.kind == .changed && bothHeld && aWriting && bWaits && bWriting && wall.carried.isEmpty
                      && [aPanel, bPanel].allSatisfy { $0?.contentView is DraggablePicture })
                board("## New\n\n- [ ] Book the train tickets ^bbbb2\n- [ ] Pay the flat rent ^dddd4\n")
                var ends = endings; _ = act("bbbb2"); _ = act("dddd4")
                legs.go([.init(at: NSPoint(x: 300, y: 200), scene: "penning")])
                let replaced = endings == ends + 2 && wall.carried.isEmpty; await waitDone()
                board("## New\n\n- [ ] Book train tickets today ^bbbb2\n- [ ] Pay the flat rent now ^dddd4\n- [ ] Call mum ^ffff6\n")
                ends = endings; _ = act("bbbb2"); _ = act("dddd4"); let new = act("ffff6"); let newHidden = !(new?.change.panel.isVisible ?? true)
                legs.stop()
                let stopped = endings == ends + 3 && wall.carried.isEmpty; await waitDone()
                check("another errand or a stop ends every sticker in line at once, each drawn as the board has it; a new one waiting isn't there yet",
                      replaced && stopped && new?.kind == .added && newHidden && [aPanel, bPanel, new?.change.panel].allSatisfy { $0?.contentView is DraggablePicture && $0?.isVisible == true })
                // The same sticker twice in line: the later act leaves it to the earlier until its turn; one refused meanwhile
                // doesn't take it from the earlier one's hands.
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Pay the flat rent now ^dddd4\n- [ ] Call mum ^ffff6\n- [ ] Buy milk ^gggg7\n")
                let fresh = act("gggg7"); try? await Task.sleep(for: .milliseconds(60))
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Pay the flat rent now ^dddd4\n- [ ] Call mum ^ffff6\n- [ ] Buy oat milk ^gggg7\n")
                let again = act("gggg7"), small = { (fresh?.change.panel.frame.width ?? 999) < BoardWall.window.width }
                let stillInHands = small()
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Pay the flat rent now ^dddd4\n- [ ] Call mum ^ffff6\n- [ ] Buy two oat milks ^gggg7\n")
                model.reduceMotion = { true }; let refusedAct = act("gggg7"); model.reduceMotion = { false }
                let keptInHands = small() && wall.carried["gggg7"] != nil
                await waitDone()
                check("added and then changed in one answer: it stays in its hands until put down, a refused change doesn't take it, and it ends as the board has it",
                      fresh?.kind == .added && again?.kind == .changed && refusedAct != nil && stillInHands && keptInHands && wall.carried.isEmpty
                      && fresh.map { $0.change.panel.frame.width == BoardWall.window.width && $0.change.panel.contentView is DraggablePicture } ?? false)
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Pay the flat rent now ^dddd4\n- [ ] Call mum ^ffff6\n- [ ] Buy two oat milks ^gggg7\n- [ ] Post the letter ^hhhh8\n")
                let brought = act("hhhh8"); try? await Task.sleep(for: .milliseconds(60))
                let spotH = wall.places["hhhh8"].map(BoardWall.rect), handsH = brought?.change.panel.frame.width ?? 999 < BoardWall.window.width
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Pay the flat rent now ^dddd4\n- [ ] Call mum ^ffff6\n- [ ] Buy two oat milks ^gggg7\n")
                let takenOff = act("hhhh8"); await waitDone()
                check("added and then taken off in one answer: it is fetched from its place, not from where its hands held it", handsH && takenOff?.kind == .removed
                      && same(takenOff?.change.from, spotH) && !(takenOff?.change.panel.isVisible ?? true) && wall.carried.isEmpty)
                // Not able to act any more at its turn (Reduce motion turned on): the rest of the line just shows.
                board("## New\n\n- [ ] Book the tickets ^bbbb2\n- [ ] Pay rent ^dddd4\n- [ ] Call mum ^ffff6\n- [ ] Buy two oat milks ^gggg7\n")
                let c = act("bbbb2"), e = act("dddd4"); model.reduceMotion = { true }
                var eWritten = false
                for _ in 0..<300 where !legs.idle { try? await Task.sleep(for: .milliseconds(15)); if written(e?.change.panel, e) { eWritten = true } }
                model.reduceMotion = { false }; await waitDone()
                check("Reduce motion on before its turn: that sticker isn't acted out, and shows as the board has it", c?.kind == .changed && e?.kind == .changed && !eWritten
                      && wall.carried.isEmpty && e?.change.panel.contentView is DraggablePicture)
                // The reply's own scene gives way to its sticker acts; a scene it didn't begin in this reply still keeps it put.
                giveTestPastimes(); model.busy = true; model.turn += 1; model.take(stage: ["scene": "coffee"])
                let staged = model.askedMood != nil && model.stagedNow && legs.whyStays == nil      // playing, but its own: it doesn't keep it put
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Pay rent today ^dddd4\n- [ ] Call mum ^ffff6\n- [ ] Buy two oat milks ^gggg7\n")
                model.reduceMotion = { true }; let refusedStill = act("dddd4"); let sceneKept = model.askedMood != nil; model.reduceMotion = { false }
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Pay rent this week ^dddd4\n- [ ] Call mum ^ffff6\n- [ ] Buy two oat milks ^gggg7\n")
                model.sceneWaiting[990] = (Sketch(name: "kept", about: "", when: ["any"], script: "scene = { }"), Date(), true, CharacterPack.chosen.id, [])      // a kept scene's film on its way
                let overStaged = act("dddd4"); let tookOver = wall.carried["dddd4"] != nil && legs.whyStays == nil && model.askedMood == nil && model.sceneWaiting[990] == nil
                await waitDone()
                model.take(stage: ["scene": "coffee"]); model.turn += 1
                board("## New\n\n- [ ] Book tickets ^bbbb2\n- [ ] Pay rent tomorrow ^dddd4\n- [ ] Call mum ^ffff6\n- [ ] Buy two oat milks ^gggg7\n")
                // The user's rule: what it changes it touches. A scene from an earlier request gives way too, and it
                // goes with nobody at the keys (a spoken request, hands off).
                model.userPresent = { false }
                let overOlder = act("dddd4"); let wentAnyway = wall.carried["dddd4"] != nil && model.askedMood == nil
                model.userPresent = { true }; await waitDone()
                model.busy = false; model.dropPerformance()
                check("the reply's own scene gives way to the sticker act it asks for; so does a scene from an earlier request, and nobody at the keys doesn't keep it put",
                      staged && overStaged?.kind == .changed && tookOver && overOlder != nil && wentAnyway)
                check("refused for a reason of the app's (Reduce motion), the reply's own scene goes on", refusedStill != nil && sceneKept)
                // With no scene there ("none") it still stands while it writes: the note isn't written by itself.
                let noScene = overOlder?.acts(scene: "none", seconds: 0, writing: 0.6).last?.writing?.seconds, withScene = overOlder?.acts(scene: "penning", seconds: nil, writing: 0.6).last?.writing?.seconds
                check("a changed sticker with no scene there: it stays for the writing; with a scene, the scene is its time there", noScene == 0.6 && withScene == 0.6)
                board("## New\n\n- [ ] Book tickets ^bbbb2\n"); wall.refresh(); try? await Task.sleep(for: .seconds(BoardWall.claimFor + 0.3))

                // Hanging off the desktop's edge, it is written all the same: the pencil goes along the part in view.
                if let screen = NSScreen.screens.first(where: { s in !NSScreen.screens.contains { $0.frame.maxX > s.frame.maxX && $0.frame != s.frame } })?.frame {
                    for (side, x) in [("left", (NSScreen.screens.map(\.frame.minX).min() ?? 0) - 70), ("right", screen.maxX - 90)] {
                        let owner = NSScreen.screens.map(\.frame).first { side == "left" ? $0.minX == x + 70 : $0 == screen } ?? screen
                        wall.places["bbbb2"] = [x, owner.minY + 300]
                        board("## New\n\n- [ ] Book tickets \(side) ^bbbb2\n")
                        let edge = act("bbbb2"); var tips: [CGFloat] = []
                        for _ in 0..<300 where !legs.idle {
                            if model.errandMood == .penning, let tool = model.heldTool, tool.kind == .pencil, let at = tool.contact(at: feet.p) { tips.append(at.x) }
                            try? await Task.sleep(for: .milliseconds(15))
                        }
                        await waitDone()
                        let seen = (max(x, owner.minX), min(x + BoardWall.window.width, owner.maxX))
                        check("a sticker hanging off the \(side) edge is written along the part in view, and ends whole", edge?.kind == .changed && edge?.completed == true
                              && tips.count > 5 && tips.allSatisfy { $0 >= seen.0 - 0.01 && $0 <= seen.1 + 0.01 } && (tips.max() ?? 0) > seen.1 - 20 && owner.contains(feet.p)
                              && edge?.change.panel.contentView is DraggablePicture)
                    }
                }
                // Between two screens, side by side or one above the other: along the one that shows most of it, where the body is drawn.
                let note = CGRect(x: 1400, y: 300, width: 190, height: 180), pen = CGPoint(x: 60, y: 20), low = CGRect(x: 0, y: 0, width: 1512, height: 982)
                check("a sticker between two screens is written on the one that shows most of it",
                      Errands.line(on: note, tip: pen, screens: [low, CGRect(x: 1512, y: 0, width: 1920, height: 1080)]) == .init(display: low, from: 1400, to: 1512, y: 390, left: false)
                      && Errands.line(on: note.offsetBy(dx: -900, dy: 650), tip: pen, screens: [low, CGRect(x: 37, y: 982, width: 1920, height: 1080)])
                          == .init(display: CGRect(x: 37, y: 982, width: 1920, height: 1080), from: 500, to: 690, y: 1040, left: false)
                      && Errands.line(on: note.offsetBy(dx: 5000, dy: 0), tip: pen, screens: [low]) == nil)
                wall.places["bbbb2"] = [300, 300]
                board("## New\n\n- [ ] Book tickets ^bbbb2\n"); wall.refresh(); try? await Task.sleep(for: .seconds(BoardWall.claimFor + 0.3))

                // No act claims it (a change made in Obsidian): it just shows, and a removed one just goes.
                wall.refresh(); try? await Task.sleep(for: .milliseconds(100))
                let other = NSApp.windows.first { $0.isVisible && $0.level == BoardWall.level && $0 !== held }
                board("## New\n\n")
                wall.refresh(); let lingers = other?.isVisible ?? false
                try? await Task.sleep(for: .seconds(BoardWall.claimFor + 0.3))
                check("a removal no act claims stays a moment, then goes", lingers && !(other?.isVisible ?? true) && wall.claim("bbbb2") == nil)

                // An errand replaced or stopped ends once, and the note is let go; one refused ends at once.
                var first = 0, second = 0
                legs.go([.init(at: NSPoint(x: 2000, y: 200), scene: "penning")], ended: { first += 1 })
                try? await Task.sleep(for: .milliseconds(100))
                legs.go([.init(at: NSPoint(x: 300, y: 200), scene: "penning")], ended: { second += 1 })
                try? await Task.sleep(for: .milliseconds(100)); legs.stop()
                model.hiding = Hiding(spot: .init(part: .head, anchor: .zero, host: nil), words: "", since: Date())
                var refused = 0; let went = legs.go([.init(at: .zero, scene: "penning")], ended: { refused += 1 })
                check("an errand replaced or stopped ends once; one that can't set off ends at once", first == 1 && second == 1 && !went && refused == 1)
                try? FileManager.default.removeItem(at: file)
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-board-memory": a board file that goes missing for a moment, in the test's own notes folder.
    static func boardMemory(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-board-memory" {
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["boardShown": false], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                guard let file = BoardWall.file, ProcessInfo.processInfo.environment["CA_USER_FOLDER"] != nil else { print("needs check.sh's notes folder"); exit(1) }
                try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? "## New\n\n- [ ] Call the bank ^aaaa1\n- [ ] Book tickets ^bbbb2\n\n## Done\n\n".write(to: file, atomically: true, encoding: .utf8)
                let wall = BoardWall(), now = Date()
                var coach = BoardMemory()
                let unreadAtFirst = !wall.hasRead
                wall.refresh(now: now); coach.observe(wall.cards, now: now)
                wall.places = ["aaaa1": [10, 10], "bbbb2": [20, 20]]
                let read = wall.cards.count == 2 && coach.memory.count == 2
                try? FileManager.default.removeItem(at: file)
                wall.refresh(now: now.addingTimeInterval(3)); coach.observe(wall.cards, now: now.addingTimeInterval(3))
                check("the board is read, and until then it counts as not read (its stickers' memory waits)", read && unreadAtFirst && wall.hasRead)
                check("a board file gone for a moment keeps its stickers, places and memory", wall.cards.count == 2 && wall.places.count == 2 && coach.memory.count == 2)
                try? "## New\n\n- [ ] Call the bank ^aaaa1\n- [ ] Book tickets ^bbbb2\n\n## Done\n\n".write(to: file, atomically: true, encoding: .utf8)
                wall.refresh(now: now.addingTimeInterval(6))
                check("and when it is back, nothing has moved", wall.cards.map(\.id) == ["aaaa1", "bbbb2"] && wall.places.count == 2)
                wall.wasShown = true; wall.refresh(now: now.addingTimeInterval(9))
                check("hiding the board forgets no places", wall.places.count == 2 && !wall.wasShown)
                // After a shared screen, away from the board's desktop: not counted as shown, and back without a desktop switch.
                let homeWas = wall.onHomeNow; UserDefaults.standard.setVolatileDomain(["boardShown": true], forName: UserDefaults.argumentDomain)
                wall.onHomeNow = { false }; wall.refresh(now: now.addingTimeInterval(10)); let notYet = !wall.wasShown && wall.unseen != nil
                wall.onHomeNow = { true }; wall.refresh(now: now.addingTimeInterval(12))
                check("stickers come back once their desktop shows, and are known to be out of sight until then", notYet && wall.wasShown && wall.unseen == nil)
                BoardWall.presenting = true; wall.hideForSharing(); let whileShared = wall.unseen?.contains("shared") == true; BoardWall.presenting = false
                check("while the screen is shared it knows the stickers are hidden", whileShared)
                // Its window may be on a Retina screen while the user works on an ordinary one, or the other way round.
                let still = (BoardWall.picture(of: wall.cards[0], today: "2026-01-01") as? NSImageView)?.image
                func wide(_ scale: CGFloat) -> CGFloat {
                    guard let still else { return 0 }
                    let t = NSAffineTransform(); t.scale(by: scale)
                    return CGFloat(still.bestRepresentation(for: NSRect(origin: .zero, size: still.size), context: nil, hints: [.ctm: t])?.pixelsWide ?? 0) / still.size.width
                }
                check("a sticker is sharp on a Retina screen and on an ordinary one, whichever the user works on", wide(1) == 1 && wide(2) == 2)
                // A screen above another, and its feet a point below the lower one's edge.
                let two = [CGRect(x: 0, y: 0, width: 1512, height: 982), CGRect(x: 37, y: 982, width: 1920, height: 1080)]
                check("standing just off a screen's edge, it still goes to stickers, on this screen and the other",
                      Errands.route(from: CGPoint(x: 1363, y: -1.24), to: CGPoint(x: 100, y: 700), screens: two) == [CGPoint(x: 100, y: 700)]
                      && Errands.route(from: CGPoint(x: 1363, y: -1.24), to: CGPoint(x: 100, y: 1500), screens: two)?.count == 2)
                check("a place off every screen is still no place to go", Errands.route(from: CGPoint(x: 10, y: 10), to: CGPoint(x: -500, y: 10), screens: two) == nil)
                wall.onHomeNow = homeWas
                try? FileManager.default.removeItem(at: file)
                let numbered = BoardCard.parse("## New\n\n- [ ] Fix issue #12 today #high #4 ^abcd12\n").first
                let coloured = BoardCard.parse("## New\n\n- [ ] Seeds #colour/green #3 ^abcd13\n- [ ] Odd #colour/tartan ^abcd14\n").map(\.colour)
                check("a sticker's colour is read from its tag; an unknown one is plain yellow", coloured == ["green", ""])
                check("a \"#12\" in a title stays there; the number is the card's own", numbered?.number == 4 && numbered?.title == "Fix issue #12 today" && numbered?.importance == "high")
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }
}
