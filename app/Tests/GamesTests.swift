import SwiftUI
import AppKit
import Combine
import WebKit
import EventKit

// Self-tests (Games: hide and seek, catch me). Each is started by its own flag; see SelfTests.run.
@MainActor extension SelfTests {
    // "--selftest-hide <png>": hiding places and game rules on made-up windows, and a picture of each piece.
    static func hide(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-hide" {
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "peekAtScreen": false], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                let screen = CGRect(x: 0, y: 30, width: 1440, height: 800)
                let back = Win(id: 1, frame: CGRect(x: 200, y: 200, width: 700, height: 450))
                let front = Win(id: 2, frame: CGRect(x: 600, y: 120, width: 500, height: 400))
                let spots = HidingPlaces.behindWindows([front, back], screens: [screen])
                check("window edges give places, on both windows and of every kind", Set(spots.compactMap { $0.host?.id }) == [1, 2] && Set(spots.map(\.part)).count == 4)
                check("every piece is on screen and outside its window", spots.allSatisfy { screen.contains($0.frame(more: true)) && $0.frame(more: true).intersection($0.host!.frame).width * $0.frame(more: true).intersection($0.host!.frame).height < 0.5 })
                check("nothing hides where the front window is in the way", spots.filter { $0.host?.id == 1 }.allSatisfy { !HidingPlaces.covered($0.needsClear, by: [front]) })
                let full = Win(id: 3, frame: screen)
                check("a window filling the screen leaves no window edge", HidingPlaces.behindWindows([full], screens: [screen]).isEmpty)
                let spot = spots.first { $0.host?.id == 1 }!
                check("an untouched window keeps the secret", HidingPlaces.check(spot, windows: [front, back], stillExists: { _ in true }) == .shown)
                check("moving or closing its window gives it away", HidingPlaces.check(spot, windows: [front, Win(id: 1, frame: back.frame.offsetBy(dx: 30, dy: 0))], stillExists: { _ in true }) == .caught
                      && HidingPlaces.check(spot, windows: [front], stillExists: { _ in false }) == .caught)
                check("a window brought over it, or another desktop, only hides it", HidingPlaces.check(spot, windows: [Win(id: 9, frame: screen), back], stillExists: { _ in true }) == .covered
                      && HidingPlaces.check(spot, windows: [], stillExists: { _ in true }) == .covered)

                let little = spots + HidingPlaces.behindScreen([screen])
                check("just a little shows: under 60% of the late hint, for every part", PeekPart.allCases.allSatisfy { p in
                    let a = p.crop(more: false), b = p.crop(more: true); return a.width * a.height < 0.6 * b.width * b.height })
                // The piece is cut from this character's own shape, measured from its idle picture.
                let wide = PeekPart.measure([Film.Shape(kind: .rect, box: CGRect(x: -2, y: -3, width: 18, height: 12)), Film.Shape(kind: .line, points: [CGPoint(x: 0, y: 9), CGPoint(x: 17, y: 9)]), Film.Shape(kind: .shadow, amount: 1)])
                let wideHead = PeekPart.head.crop(more: false, body: wide), plainHead = PeekPart.head.crop(more: false, body: PeekPart.standard)
                check("the peek is cut from the character's own shape (its picture measured); with none, the shape it was made for",
                      wide == CGRect(x: 0, y: 51, width: 160, height: 108) && wideHead.minY == 51 && wideHead.width > plainHead.width && plainHead == CGRect(x: 26, y: 78, width: 108, height: 25)
                      && PeekPart.measure([]) == PeekPart.standard && PeekPart.measure([Film.Shape(kind: .rect, box: CGRect(x: 0, y: 0, width: 1, height: 1))]) == PeekPart.standard)
                check("small hiding places stay on screen and outside windows", !little.isEmpty && little.allSatisfy { s in
                    guard screen.contains(s.frame(more: true)) else { return false }
                    guard let host = s.host else { return true }
                    let o = s.frame(more: true).intersection(host.frame); return o.isNull || o.width * o.height < 0.5 })

                // What it may perceive on the desktop: named, not measured; whose, never what is in them.
                let right = CGRect(x: 1440, y: 0, width: 1920, height: 1080), main = CGRect(x: 0, y: 0, width: 1440, height: 900)
                let named = Desktop.screens([(main, screen), (right, right), (CGRect(x: 1440, y: 1080, width: 800, height: 600), CGRect(x: 1440, y: 1080, width: 800, height: 600))])
                check("desktop: screens are named main and by where they are beside it", named.map(\.name) == ["main", "right", "right 2"])
                let mail = Win(id: 5, frame: CGRect(x: 20, y: 60, width: 1000, height: 700), pid: 11, owner: "Mail")
                let wins = [Win(id: 4, frame: CGRect(x: 100, y: 100, width: 500, height: 400), pid: 10, owner: "Safari"), mail,
                            Win(id: 6, frame: CGRect(x: 1500, y: 100, width: 600, height: 500), pid: 12, owner: "Safari"),
                            Win(id: 7, frame: CGRect(x: 900, y: 500, width: 300, height: 200), pid: 13, owner: "1Password")]
                let names = Desktop.named(wins) { $0.pid == 13 ? nil : $0.owner }
                check("desktop: windows are named by whose they are; a second of an app gets a number; a private app is not named",
                      names.map(\.name) == ["Safari", "Mail", "Safari 2", "window"])
                check("desktop: an owner whose name holds a private app's is not named either", !Desktop.mayName("Open and Save Panel Service (1Password)", privateNames: ["1Password"])
                      && Desktop.mayName("Safari", privateNames: ["1Password", ""]))
                check("desktop: how much the windows in front cover", Desktop.covered(mail.frame, by: []) == 0 && Desktop.covered(wins[0].frame, by: [mail.frame]) == 1
                      && Desktop.covered(mail.frame, by: [wins[0].frame]) > 0.1 && Desktop.covered(mail.frame, by: [wins[0].frame]) < 0.4)
                let told = Desktop.told(screens: Array(named.prefix(2)), windows: names, me: CGRect(x: 900, y: 600, width: 140, height: 100), away: nil,
                                        own: [("the board, 2 stickers", [CGRect(x: 1200, y: 40, width: 190, height: 180), CGRect(x: 1200, y: 230, width: 190, height: 180)])])
                check("desktop: the screens, where it is, each window with its screen, place, size and whether it is in view, and its own things",
                      told.contains("\"main\" (with the menu bar), \"right\" (right of the main one)") && told.contains("You: on \"main\", in the lower part, right of the middle, in front of \"Mail\".")
                      && told.contains("- \"Safari\": on \"main\", in the upper part, left of the middle; middle-sized; in view") && told.contains("- \"Mail\": on \"main\"") && told.contains("large; partly behind others")
                      && told.contains("- \"Safari 2\": on \"right\"") && told.contains("- \"window\": on \"main\"") && !told.contains("1Password")
                      && told.contains("Your own things: the board, 2 stickers, on \"main\", in the upper part, at the right."))
                check("desktop: out of sight, or with nothing open", Desktop.told(screens: named, windows: [], me: nil, away: nil, own: []).contains("You: out of sight.\nWindows: none in view.\nYour own things: none on the screen."))
                check("desktop: only the front ones are listed, the rest counted", Desktop.told(screens: named, windows: Desktop.named((0..<20).map { Win(id: $0, frame: main, owner: "Notes") }) { $0.owner }, me: nil, away: nil, own: []).contains("- and 5 more behind them"))
                do {
                    let d = Model(); var said = ""; d.testSend = { if $0["type"] as? String == "app_result" { said = $0["text"] as? String ?? "" } }
                    d.windowList = { wins }; d.windowOwner = { $0.pid == 13 ? nil : $0.owner }; d.desktopScreens = { Array(named.prefix(1)) }; d.creatureFrame = { nil }
                    d.receive(["type": "app_tool", "id": 1, "name": "desktop", "args": [String: Any]()])
                    check("desktop: the tool answers at once, also outside a request; a window on no screen is not in view", said.hasPrefix("Screens: \"main\"") && !said.contains("Safari 2") && said.contains("You: out of sight."))
                    check("desktop: which window each name meant is kept, for the movements", d.desktopNames == ["Safari": 4, "Mail": 5, "Safari 2": 6, "window": 7])
                    for tool in ["mcp__mac__desktop", "mcp__mac__move"] {
                        let p = Model(); p.receive(["type": "tool", "name": tool])
                        check("\(tool.dropFirst(10)): it tells which apps are open, so the conversation counts as private from then on", p.privateTalk)
                    }
                    d.chase = Chase(area: CGSize(width: 800, height: 600), now: Date()); check("desktop: while it runs about in catch me it says so", d.desktopTold().contains("You: running about the screens in a game of catch me.")); d.chase = nil
                    check("desktop: it is told whether hiding by a line on the screen is allowed: chosen and allowed by macOS, else off",
                          d.desktopTold().hasSuffix(Model.linesNote(chosen: ScreenLook.chosen, allowed: ScreenLook.allowed)) && Model.linesNote(chosen: true, allowed: true).contains("is allowed")
                          && Model.linesNote(chosen: true, allowed: false).contains("is off") && Model.linesNote(chosen: false, allowed: true).contains("is off"))
                }

                // Moving and hiding: where is the assistant's to name; what happens is told to it.
                let fw = Win(id: 2, frame: front.frame, pid: 2, owner: "Safari"), bw = Win(id: 1, frame: back.frame, pid: 1, owner: "Mail")
                let m = Model(); var sent: [[String: Any]] = []; m.testSend = { sent.append($0) }
                var windows = [fw, bw]
                m.windowList = { windows }; m.windowExists = { id in windows.contains { $0.id == id } }; m.screenAreas = { [screen] }
                m.windowOwner = { $0.owner }; m.desktopScreens = { [Desktop.Screen(name: "main", frame: CGRect(x: 0, y: 0, width: 1440, height: 830), visible: screen)] }
                var answers: [(ok: Bool, told: String)] = []
                @MainActor func move(_ a: [String: Any]) { m.move(a) { answers.append(($0, $1)) } }
                @MainActor func run(_ from: Double, _ to: Double) { let t = m.hiding?.since ?? Date(); for tenth in Int(from * 10)...Int(to * 10) { m.play(now: t.addingTimeInterval(Double(tenth) / 10)) } }
                @MainActor func events() -> [[String: Any]] { sent.filter { $0["type"] as? String == "event" } }
                @MainActor func done() { m.receive(["type": "done", "ok": true, "turn": m.turn]) }
                move(["how": "hide", "window": "Mail", "side": "top", "tell_after": 20])
                check("move: it hides behind a window named as desktop names it, at the side asked, and is told where and what it will hear",
                      answers.last?.ok == true && answers.last!.told.contains("behind \"Mail\", at its top side") && answers.last!.told.contains("after 20 s if you are still hidden")
                      && m.hiding?.spot.host?.id == 1 && m.hiding?.spot.part == .head)
                check("it sinks out of sight first, in its hiding scene, with no cloud", m.mood(at: Date()) == .hiding && m.peek == nil && !m.showsCloud)
                run(0, 1); check("then only a little of it shows", m.peek?.more == false && m.hiding?.hiddenAt != nil)
                m.passTime(now: Date().addingTimeInterval(200)); check("no idle activities while it hides", m.pastime == nil)
                run(1.1, 20.5); let quiet = events().isEmpty
                run(20.6, 21.5)
                check("after the seconds it chose it is told, once, that it is still hidden", quiet && events().count == 1 && events()[0]["kind"] as? String == "hiding"
                      && (events()[0]["facts"] as? String ?? "").contains("nobody has found you yet") && m.hiding?.tellAfter == nil)
                done(); run(21.6, 40); check("and not again", events().count == 1)
                move(["how": "peek"]); check("a peek named nowhere while it hides shows more of it where it is", m.peek?.more == true && answers.last?.told.contains("More of you shows") == true)
                move(["how": "peek", "tell_after": 20]); m.play(now: Date().addingTimeInterval(1)); let notYet = events().count == 1
                m.play(now: Date().addingTimeInterval(21)); done(); m.play(now: Date().addingTimeInterval(21.1))
                check("set again while hidden, the seconds count from then, and it is told once more", notYet && events().count == 2)
                done(); m.found(); m.play(now: Date())
                check("clicking the part that shows brings it out there, and it is told it was found, where and after how long",
                      m.hiding == nil && m.peek == nil && (events().last?["facts"] as? String ?? "").contains("The user found you") && (events().last?["facts"] as? String ?? "").contains("Mail"))
                done()
                move(["how": "hide", "window": "Mail"]); run(0, 1.2); windows = [fw]; m.play(now: Date().addingTimeInterval(5))
                check("its window closed: it comes out and is told its hiding place gave it away", m.hiding == nil && (events().last?["facts"] as? String ?? "").contains("gave you away"))
                done(); windows = [fw, bw]
                move(["how": "hide", "window": "Mail"]); run(0, 1.2); windows = [Win(id: 9, frame: screen), fw, bw]; m.play(now: Date().addingTimeInterval(5))
                check("a window brought over it only hides it more", m.hiding != nil && m.peek?.covered == true); windows = [fw, bw]
                m.busy = true; m.found(); m.busy = false; m.input = "found you!"; m.submit()
                check("told while a request runs: it comes with that request", m.hidingNews.isEmpty && ((sent.last { $0["type"] as? String == "user" }?["held"] as? [String])?.joined().contains("The user found you") ?? false))
                m.receive(["type": "done", "ok": true, "turn": m.turn]); m.sleepNowForTests()
                move(["how": "hide", "screen": "main", "side": "left"])
                check("it hides behind a screen's edge too, at the side asked", m.hiding?.spot.host == nil && m.hiding.map { $0.spot.side(of: screen) } == "left" && answers.last?.told.contains("the edge of the screen \"main\"") == true)
                var going: NSPoint?, arrivedGo: ((Bool, String) -> Void)?
                m.goTo = { at, _, _, done in going = at; arrivedGo = done }
                let priorAnswers = answers.count
                move(["how": "go", "window": "Safari"])
                check("a walk is not reported on departure", going != nil && answers.count == priorAnswers)
                arrivedGo?(true, "Arrived.")
                check("going: it comes out first and goes to the window, at its bottom edge", m.hiding == nil && going == NSPoint(x: front.frame.midX, y: 830 - (front.frame.maxY - 8)) && answers.last?.told == "Arrived.")
                move(["how": "go", "screen": "main", "side": "right"]); check("or to a side of a screen", going?.x == screen.maxX - 90)
                arrivedGo?(false, "Interrupted.")
                check("interrupted walking cannot report arrival", answers.last?.ok == false && answers.last?.told == "Interrupted.")
                move(["how": "go"]); check("named nowhere, it stays and is told why", answers.last?.told.hasPrefix("You stay where you are") == true)
                move(["how": "hide", "window": "Notes"]); check("a name desktop didn't give is refused", answers.last?.ok == false && answers.last!.told.contains("No window named \"Notes\""))
                windows = [Win(id: 3, frame: screen, pid: 3, owner: "Preview")]
                move(["how": "hide", "window": "Preview"]); check("a window with no room around it is refused, with why", answers.last?.ok == false && answers.last!.told.contains("no room to hide") && m.hiding == nil)
                windows = [fw, bw]
                move(["how": "hide", "window": "Mail", "line": true]); check("hiding by a line seen on the screen asks for the switch in Settings", answers.last?.ok == false && answers.last!.told.contains("off in Settings"))
                var walked: NSPoint?; m.walkTo = { at, then in walked = at; then(false); return nil }
                move(["how": "hide", "window": "Mail", "side": "top"]); check("stopped on the way, it doesn't hide, and is told so", m.hiding == nil && answers.last?.ok == false && walked != nil)
                m.walkTo = { _, _ in "the user is dragging you" }
                move(["how": "hide", "window": "Mail"]); check("when it may not walk it stays, and says why", m.hiding == nil && answers.last?.told == "You stay where you are (the user is dragging you), so you don't hide.")
                var arrive: ((Bool) -> Void)?; m.walkTo = { _, then in arrive = then; return nil }
                move(["how": "hide", "window": "Mail"]); m.stop(); arrive?(true)
                check("stopped while it walks there, it doesn't hide when it arrives", m.hiding == nil && answers.last?.ok == false)
                move(["how": "hide", "window": "Mail"]); m.receive(["type": "permission", "id": 7, "tool": "Bash", "detail": "ls", "sessionRule": "", "builder": true])
                check("a card that comes while it walks to hide waits too", m.approvals.isEmpty && m.heldCards.count == 1)
                arrive?(false); try? await Task.sleep(for: .milliseconds(50))
                check("and shows when it doesn't hide after all", m.heldCards.isEmpty && m.approvals.map(\.id) == [7]); m.approvals = []; m.cardsWaitUntil = .distantPast
                m.walkTo = { _, then in let before = arrive; arrive = then; before?(false); return nil }     // as Errands: a new walk ends the one under way
                move(["how": "hide", "window": "Mail"]); m.receive(["type": "permission", "id": 8, "tool": "Bash", "detail": "ls", "sessionRule": "", "builder": true])
                move(["how": "hide", "screen": "main"])
                check("hiding somewhere else while it walks to the first place keeps the card waiting", m.heldCards.count == 1 && m.approvals.isEmpty && m.hidingSoon)
                m.stopWalking = { arrive?(false) }; m.stopHiding(); try? await Task.sleep(for: .milliseconds(50))       // Esc on the way
                check("Esc on its way to hide: it stops there and doesn't hide, and the card shows", m.hiding == nil && !m.hidingSoon && answers.last?.ok == false && m.approvals.map(\.id) == [8])
                m.approvals = []; m.cardsWaitUntil = .distantPast; m.stopWalking = {}
                // Words said before the hide come first: it sets off once they end; stopped meanwhile, it doesn't go.
                // Then the seeker's eyes are shut a moment (2 s in the app; shorter here) before it sets off.
                let usersPause = m.afterWordsPause; m.afterWordsPause = 0.2
                var setOffAt: NSPoint?; m.walkTo = { at, then in setOffAt = at; then(true); return nil }
                m.speaking = true; move(["how": "hide", "window": "Mail"]); let waited = setOffAt == nil && m.hiding == nil && m.hidingSoon
                m.speaking = false; let atWordsEnd = setOffAt == nil; try? await Task.sleep(for: .milliseconds(350))
                check("a hide waits for the words said before it, then a moment more (2 s), then sets off", usersPause == 2 && waited && atWordsEnd && setOffAt != nil && m.hiding != nil && answers.last?.ok == true)
                m.stopHiding(); setOffAt = nil
                m.speaking = true; move(["how": "hide", "window": "Mail"]); m.stopHiding(); let toldAtOnce = answers.last?.ok == false && !m.hidingSoon; m.speaking = false
                check("stopped while its words are said, it never sets off and is told at once", toldAtOnce && setOffAt == nil && m.hiding == nil)
                // Two hides while it speaks: the first is told at once it didn't hide, the second sets off after the words.
                m.speaking = true; move(["how": "hide", "window": "Mail"]); let firstCount = answers.count
                move(["how": "hide", "screen": "main"]); let firstTold = answers.count == firstCount + 1 && answers.last?.ok == false && setOffAt == nil
                m.speaking = false; try? await Task.sleep(for: .milliseconds(350))
                check("a second hide while it speaks: the first is answered at once, the second sets off once the words end", firstTold && setOffAt != nil && m.hiding?.spot.host == nil && answers.last?.ok == true)
                m.stopHiding(); setOffAt = nil
                // Words cut off (an error says "something went wrong" over them): it doesn't set off after all.
                m.speaking = true; move(["how": "hide", "window": "Mail"]); m.speaker.stop()
                check("words cut off by a stop or an error: the waiting hide never sets off and is told so", setOffAt == nil && m.hiding == nil && !m.hidingSoon && answers.last?.ok == false)
                // In the moment after the words: a stop answers at once, a turn that failed doesn't hide, a refused move ends it too.
                var count = answers.count
                m.speaking = true; move(["how": "hide", "window": "Mail"]); m.speaking = false; m.stopHiding()
                let stopNow = answers.count == count + 1 && answers.last?.ok == false && !m.hidingSoon
                try? await Task.sleep(for: .milliseconds(350))
                check("stopped in the moment after its words: told at once, and it never sets off", stopNow && setOffAt == nil && answers.count == count + 1)
                count = answers.count
                m.busy = true; m.speaking = true; move(["how": "hide", "window": "Mail"]); m.speaking = false; m.busy = false
                try? await Task.sleep(for: .milliseconds(350))
                check("a turn that failed in that moment: it doesn't hide, and the cards it held go", setOffAt == nil && m.hiding == nil && !m.hidingSoon && answers.count == count + 1 && answers.last?.ok == false)
                count = answers.count
                m.speaking = true; move(["how": "hide", "window": "Mail"]); move(["how": "hide", "window": "Nowhere"]); let both = answers.count == count + 2; m.speaking = false
                try? await Task.sleep(for: .milliseconds(350))
                check("a second move refused while the first waits for its words: both are answered at once, and neither hides",
                      both && answers.count == count + 2 && answers.suffix(2).allSatisfy { !$0.ok } && setOffAt == nil && !m.hidingSoon)
                // Words shown with no voice (speech off) get the same moment; with none at all it sets off at once.
                m.busy = true; m.text = "Close your eyes"; move(["how": "hide", "window": "Mail"]); let shownWait = setOffAt == nil
                try? await Task.sleep(for: .milliseconds(350)); let shownWent = setOffAt != nil
                m.stopHiding(); setOffAt = nil; m.text = ""; move(["how": "hide", "window": "Mail"]); let noWords = setOffAt != nil
                m.stopHiding(); setOffAt = nil; m.busy = false; m.afterWordsPause = usersPause
                check("words shown with no voice get the same moment before it sets off; with no words it sets off at once", shownWait && shownWent && noWords)
                m.walkTo = { at, then in walked = at; then(true); return nil }
                move(["how": "hide", "window": "Mail", "side": "top"])
                let standing = m.hiding.map { m.flipped($0.spot.standing) }
                check("it walks to where its whole body would be behind the window, then hides", m.hiding != nil && walked == standing && walked.map { back.frame.contains(CGPoint(x: $0.x, y: 830 - $0.y - 40)) } == true)
                run(0, 1.2); m.summon()
                check("calling it brings it out at once, untold", m.hiding == nil && m.peek == nil && m.awake && m.hidingNews.isEmpty); m.awake = false
                move(["how": "hide", "window": "Mail"]); run(0, 1.2); m.receive(["type": "permission", "id": 1, "tool": "Bash", "detail": "ls", "sessionRule": "", "builder": true])
                check("an approval request waits while it hides: a child's click can't land on Allow", m.hiding != nil && m.approvals.isEmpty && m.heldCards.count == 1)
                m.receive(["type": "permission", "id": 2, "tool": "Bash", "detail": "pwd", "sessionRule": "", "builder": true]); m.receive(["type": "cancel", "id": 2])
                check("a card withdrawn meanwhile is dropped", m.heldCards.count == 1)
                m.stopHiding(); try? await Task.sleep(for: .milliseconds(50))
                check("when it comes out the card appears, with Allow off for a moment", m.approvals.map(\.id) == [1] && m.cardsWaitUntil > Date())
                let early = sent.count; m.decide(m.approvals[0], allow: true)
                check("so a click straight away does nothing", m.approvals.count == 1 && sent.count == early); m.approvals = []
                m.cardsWaitUntil = .distantPast
                move(["how": "hide", "window": "Mail", "tell_after": 5]); run(0, 1.2); m.receive(["type": "permission", "id": 3, "tool": "Bash", "detail": "ls", "sessionRule": "", "builder": true])
                run(1.3, 7); try? await Task.sleep(for: .milliseconds(50))
                check("a card waiting when its seconds fall due brings it out, and the card shows", m.hiding == nil && m.approvals.map(\.id) == [3]
                      && (m.hidingNews + events().compactMap { $0["facts"] as? String }).joined().contains("approval card was waiting")); m.approvals = []
                // After a chase it stands where it was caught: the creature's middle to its feet, on screen.
                check("after a chase it stands where it was caught", AppDelegate.afterChase(CGPoint(x: 300, y: 200), on: NSRect(x: 0, y: 0, width: 1440, height: 900)) == NSPoint(x: 300, y: 659))
                do { let c = Model(); c.chaseArea = { CGSize(width: 800, height: 600) }; c.startChase(); c.endChase()
                    check("and the chase says where that was", c.chaseEndedAt == CGPoint(x: 400, y: 300)) }

                // Each piece, small and bigger, against the edge of a grey "window".
                let sheet = VStack(spacing: 14) {
                    ForEach(0..<2, id: \.self) { row in      // just a little, then the late hint
                        let more = row == 1
                        HStack(alignment: .center, spacing: 30) {
                            ForEach(PeekPart.allCases, id: \.self) { part in
                                let crop = part.crop(more: more)
                                let piece = Creature(mood: .idle, time: 1, shadow: false).offset(x: -crop.minX, y: -crop.minY)
                                    .frame(width: crop.width, height: crop.height, alignment: .topLeading).clipped()
                                let wall = Rectangle().fill(.gray.opacity(0.45))
                                switch part {
                                case .head: VStack(spacing: 0) { piece; wall.frame(width: 170, height: 60) }
                                case .legs: VStack(spacing: 0) { wall.frame(width: 150, height: 60); piece }
                                case .rightSide: HStack(spacing: 0) { wall.frame(width: 80, height: 130); piece }
                                case .leftSide: HStack(spacing: 0) { piece; wall.frame(width: 80, height: 130) }
                                }
                            }
                        }
                    }
                }
                let r = ImageRenderer(content: sheet.padding().background(Color(white: 0.95))); r.scale = 2
                if let cg = r.cgImage { try? NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[2])) }
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-chase": the rules of catch me on a simulated clock.
    static func chase(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-chase" {
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "language": "en", "wake": true], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                let area = CGSize(width: 1440, height: 900), t = Date()
                var random = SystemRandomNumberGenerator()
                var c = Chase(area: area, now: t)
                var inside = true, runs: [(Double, Double)] = [], departed = c.departs, far = 0.0
                for i in 0...3000 {
                    let now = t.addingTimeInterval(Double(i) * 0.04); c.step(now: now, using: &random)
                    let p = c.position(at: now)
                    if i > 60 && !Chase.bounds(area).insetBy(dx: -1, dy: -1).contains(p) { inside = false }
                    if c.departs != departed { departed = c.departs; let d = hypot(c.to.x - c.from.x, c.to.y - c.from.y); far = max(far, d); runs.append((d, d / c.arrives.timeIntervalSince(c.departs))) }
                }
                check("it waits 2 seconds, then runs all over, always on screen", inside && runs.count > 10 && far > 600)
                check("each run is a real run at the starting speed", runs.allSatisfy { $0.0 >= 250 && abs($0.1 - 120) < 1 })
                var speeds: [Double] = [], n = Chase(area: area, now: t), at = t.addingTimeInterval(3)
                for _ in 0..<8 {
                    n.step(now: at, using: &random); speeds.append(n.speed); at += 0.5
                    let p = n.position(at: at); let miss = CGPoint(x: p.x + 150, y: p.y)
                    if n.click(miss, at: at) || n.missed != miss { wrong += 1 }
                    if !n.click(CGPoint(x: p.x + 90, y: p.y - 60), at: at) { wrong += 1 }
                    if n.click(p, at: at.addingTimeInterval(0.5)) { wrong += 1 }
                    at = n.restsUntil.addingTimeInterval(0.1)
                }
                check("a near click catches, a miss doesn't, and no double catches while it celebrates", n.catches == 8)
                var quick = Chase(area: area, now: t); quick.catches = 30
                check("faster with every catch, with no limit; a short rest always stays", zip(speeds, speeds.dropFirst()).allSatisfy { $1 - $0 == 28 } && speeds.first == 120 && quick.speed == 960 && quick.rest == 0.6)

                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "uk"], forName: UserDefaults.argumentDomain)
                let u = Model(); u.testSend = { _ in }; u.chaseArea = { area }
                u.startChase()
                check("\"Я тебе наздожену!\" starts the game", u.chase != nil); u.endChase()
                UserDefaults.standard.setVolatileDomain(["speak": false, "language": "en", "wake": true], forName: UserDefaults.argumentDomain)
                var allSaid = true
                for language in ["en", "uk"] {
                    UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": language], forName: UserDefaults.argumentDomain)
                    let v = Model(); v.testSend = { _ in }; v.chaseArea = { area }; v.startChase()
                    let said = (1...25).map { v.catchLine($0) }
                    let plain = said.enumerated().filter { ($0.offset + 1) % 5 != 0 }.map(\.element)
                    if Model.caughtLines.count != 14 || Set(plain.prefix(14)).count != 14 || Array(plain.prefix(6)) != Array(plain.dropFirst(14).prefix(6))
                        || ![5, 10, 15].allSatisfy({ Model.fasterLines.contains(said[$0 - 1]) }) || zip(said, said.dropFirst()).contains(where: ==) { allSaid = false }
                }
                check("14 catch phrases, none repeated until all are used, and a faster boast every fifth catch", allSaid)
                UserDefaults.standard.setVolatileDomain(["speak": false, "language": "en", "wake": true], forName: UserDefaults.argumentDomain)
                check("Ukrainian counts", [1, 3, 5, 12, 22].map(Model.ukrainianTimes) == ["1 раз", "3 рази", "5 разів", "12 разів", "22 рази"])

                let m = Model(); var sent: [[String: Any]] = [], said: [String] = []; m.testSend = { sent.append($0) }; m.onAlert = { said.append($0) }
                m.chaseArea = { area }
                m.startChase()
                check("asking starts it; nothing goes to Claude and the microphone closes, even with always listen", m.chase != nil && sent.isEmpty && m.wakeEnabled && !m.micWanted && !m.showsCloud)
                m.take([Meeting(id: "x", title: "Sync", start: Date().addingTimeInterval(60), place: "")], [], now: Date(), lead: 300)
                m.notify(now: Date()); check("alerts wait for the game to end", m.notices.isEmpty)
                let s = m.chase!.began
                m.runChase(now: s.addingTimeInterval(3)); let p = m.chase!.position(at: s.addingTimeInterval(3.2))
                m.chasePress(CGPoint(x: 5, y: 5), now: s.addingTimeInterval(3.2)); m.chasePress(p, now: s.addingTimeInterval(3.2))
                check("a press on it counts", m.chase?.catches == 1)
                m.runChase(now: s.addingTimeInterval(121))
                check("it ends by itself after two minutes, with the score", m.chase == nil && m.text == "You caught me 1 time! Well done!" && !m.awake)
                m.notify(now: Date()); check("then the waiting alert comes", m.notices.count == 1); m.acknowledge()
                m.startChase(); m.summon(); check("calling it ends it", m.chase == nil); m.awake = false
                m.startChase(); m.receive(["type": "permission", "id": 1, "tool": "Bash", "detail": "ls", "sessionRule": ""])
                check("an approval request waits for the game to end, unanswered", m.chase != nil && m.approvals.isEmpty && m.heldCards.count == 1)
                m.endChase(); try? await Task.sleep(for: .milliseconds(50))
                check("then its card appears", m.approvals.count == 1); m.approvals = []
                m.screenAreas = { [CGRect(x: 0, y: 30, width: 1440, height: 800)] }; m.desktopScreens = { [Desktop.Screen(name: "main", frame: CGRect(x: 0, y: 0, width: 1440, height: 830), visible: CGRect(x: 0, y: 30, width: 1440, height: 800))] }
                var refusedTold = ""; m.startChase(); m.move(["how": "hide"]) { _, told in refusedTold = told }
                check("it doesn't hide or move during catch me", m.chase != nil && m.hiding == nil && refusedTold.contains("catch me"))
                m.endChase(); m.move(["how": "hide"]) { _, _ in }; m.startChase(); check("catch me brings it out of hiding", m.hiding == nil && m.chase != nil); m.endChase()
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-chase-window": the real layer for a moment, with made-up presses and Esc sent to its window.
    static func chaseWindow(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-chase-window" {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let d = AppDelegate()
            d.makePanel(); d.panel.orderFrontRegardless()
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                let m = d.model; m.testSend = { _ in }
                let screen = NSScreen.main!
                m.chaseArea = { screen.frame.size }
                m.startChase()
                d.chaseScreens.show(m, playOn: screen); d.panel.orderOut(nil)
                try? await Task.sleep(for: .milliseconds(700))
                let panels = d.chaseScreens.panels
                check("a layer covers every screen, above the menu bar and Dock", panels.count == NSScreen.screens.count
                      && NSScreen.screens.allSatisfy { s in panels.contains { $0.frame == s.frame && $0.level == .screenSaver && !$0.ignoresMouseEvents && $0.isVisible } })
                let play = panels.first { $0.frame == screen.frame }!
                check("it takes the keyboard, so Esc works", play.isKeyWindow)
                let keys = Panel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 60), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
                let field = NSTextView(frame: NSRect(x: 0, y: 0, width: 200, height: 60)); field.string = "some answer"; keys.contentView = field; keys.makeFirstResponder(field)
                let selectAll = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: keys.windowNumber, context: nil, characters: "ф", charactersIgnoringModifiers: "ф", isARepeat: false, keyCode: 0)!
                check("⌘ keys reach text in the cloud, also on a Ukrainian layout", keys.performKeyEquivalent(with: selectAll) && field.selectedRange().length == 11)   // copy isn't tried: it would replace the real clipboard
                @MainActor func press(_ topLeft: CGPoint, _ type: NSEvent.EventType) {
                    let e = NSEvent.mouseEvent(with: type, location: NSPoint(x: topLeft.x, y: screen.frame.height - topLeft.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: play.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                    play.sendEvent(e)
                }
                press(CGPoint(x: 20, y: screen.frame.height - 20), .leftMouseDown)
                check("a miss is taken by the layer, and marked where it landed", m.chase?.catches == 0 && m.chase?.missed.map { abs($0.x - 20) < 2 && abs($0.y - (screen.frame.height - 20)) < 2 } == true)
                press(m.chase!.position(at: Date()), .leftMouseDown)
                check("a press where it is drawn catches it", m.chase?.catches == 1)
                try? await Task.sleep(for: .seconds(Chase.celebration + 0.4))
                m.tick()
                press(m.chase!.position(at: Date()), .rightMouseDown)
                check("a two-finger press counts too", m.chase?.catches == 2)
                let esc = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: play.windowNumber,
                                           context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
                play.sendEvent(esc)
                check("Esc ends the game", m.chase == nil)
                d.chaseScreens.hide()
                check("and removes every layer", d.chaseScreens.panels.isEmpty && !panels.contains { $0.isVisible })
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            app.run()
        }
    }
}
