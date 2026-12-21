import SwiftUI
import AppKit

// Moving and hiding (hide and seek is played from a skill, not coded).
// The assistant names where (`move`, bridge/mac-tools.mjs), by the names `desktop` gave: a window, a screen, a sticker.
// To go there, the creature walks, a second at most. To hide, it walks to the edge of a window or a screen, or to a line
// seen on the screen (with that switch on in Settings), sinks out of sight, and only a little of it shows; a peek shows
// more. While it hides its cloud is away: only its voice is heard. It is told, in an event of its own ("hiding"): that it
// was found (the part that shows was clicked), that its hiding place gave it away (the window moved or closed, the line
// went), and that it is still hidden, after the seconds it chose. Esc, calling it, or anything that takes the screen
// away bring it out where it hid, untold. The words, the timing and the places are the assistant's
// (assistant/plugins/conversation/skills/hide-and-seek).
@MainActor extension Model {
    // MARK: The movement tool
    func move(_ args: [String: Any], answer told: @escaping (Bool, String) -> Void) {
        // What happened at the last hiding place and wasn't told yet comes first, so it never arrives after a new one.
        let answer: (Bool, String) -> Void = { [weak self] ok, said in
            let earlier = self?.hidingNews.joined(separator: " ") ?? ""; self?.hidingNews = []
            told(ok, earlier.isEmpty ? said : "(Before this: \(earlier)) \(said)")
        }
        let mine = turn
        let how = (args["how"] as? String ?? "go").lowercased(), side = (args["side"] as? String)?.lowercased()
        guard chase == nil else { answer(false, "Not while a game of catch me is on."); return }
        lookNumber += 1          // a look for lines still under way is for an older move
        // A hide still waiting for its words is answered now (it didn't hide): a new move, refused or not, takes its place.
        if let waiting = afterWords { afterWords = nil; waiting() }

        guard leftAt == nil else { answer(false, "Not while you are leaving."); return }
        let screens = desktopScreens()
        // Where: a window by the name desktop gave it (the window it meant then), a screen by its name, a sticker.
        var window: (name: String, win: Win)?
        if let name = (args["window"] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
            let now = windowList()
            let id = desktopNames[name] ?? Desktop.named(now, owner: windowOwner).first { $0.name == name }?.win.id
            guard let w = now.first(where: { $0.id == id }), Desktop.screen(of: w.frame, in: screens) != nil else {
                answer(false, "No window named \"\(name)\" is in view now: desktop lists them by name."); return
            }
            window = (name, w)
        }
        var screen: Desktop.Screen?
        if let name = (args["screen"] as? String)?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
            guard let s = screens.first(where: { $0.name == name }) else { answer(false, "There is no screen \"\(name)\": desktop names them."); return }
            screen = s
        }
        let here = (creatureFrame() ?? hiding.map { CGRect(origin: $0.spot.anchor, size: CGSize(width: 1, height: 1)) }).flatMap { Desktop.screen(of: $0, in: screens) } ?? screens.first
        let tellAfter = (args["tell_after"] as? NSNumber).map(\.doubleValue).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        switch how {
        case "hide", "peek":
            if hiding == nil { PeekPart.body = PeekPart.measure(plainIdle()) }      // this character's own shape, kept for the whole game
            let more = how == "peek", line = args["line"] as? Bool ?? false
            // Nothing named while it hides: it shows more, or less, of itself where it is.
            if window == nil && screen == nil && !line, var h = hiding {
                h.more = more; if args["tell_after"] != nil { h.tellAfter = tellAfter; h.tellFrom = Date() }; hiding = h
                if var p = peek { p.more = more; peek = p }
                answer(true, (more ? "More of you shows where you hide " : "Only a little of you shows where you hide ") + "(\(h.words)).")
                return
            }
            if line {
                guard ScreenLook.chosen else { answer(false, "Hiding by a line on the screen is off in Settings: hide behind a window or a screen's edge."); return }
                let on = screen ?? here
                lookForLines { [weak self] found in
                    guard let self else { return }
                    guard let found, turn == mine else { answer(false, "You were moved or stopped meanwhile, so you don't hide by a line."); return }
                    let here = found.filter { s in on.map { $0.frame.contains(s.anchor) } ?? true }
                    var random = SystemRandomNumberGenerator()
                    guard let spot = ScreenEdges.choose(here, not: nil, using: &random) else {
                        answer(false, "No line on the screen\(on.map { " \"\($0.name)\"" } ?? "") is long and steady enough to hide by now."); return
                    }
                    hide(at: spot, more: more, words: "by a line seen on the screen\(on.map { " \"\($0.name)\"" } ?? "")", tellAfter: tellAfter, turn: mine, answer: answer)
                }
                return
            }
            let spots: [Spot], box: CGRect, what: String
            if let window {
                spots = HidingPlaces.behindWindows(windowList(), screens: screenAreas()).filter { $0.host?.id == window.win.id }
                box = window.win.frame; what = "behind \"\(window.name)\""
            } else if let s = screen ?? here {
                spots = HidingPlaces.behindScreen([s.visible]); box = s.visible; what = "behind the edge of the screen \"\(s.name)\""
            } else { answer(false, "There is no screen to hide on."); return }
            let sided = side.map { sd in spots.filter { $0.side(of: box) == sd } } ?? spots
            guard let spot = (sided.isEmpty ? spots : sided).randomElement() else {
                answer(false, "There is no room to hide \(what) now: it may be covered by others, too small, or too near the screen's edge."); return
            }
            let at = spot.side(of: box), other = side != nil && sided.isEmpty ? " (there was no room at its \(side!) side)" : ""
            hide(at: spot, more: more, words: "\(what), at its \(at) side", note: other, tellAfter: tellAfter, turn: mine, answer: answer)
        default:
            // Going: it comes out first if it hides. Nothing named: it comes out, or stays, where it is.
            let wasHiding = hiding != nil
            var target: NSPoint?
            if let window { target = flipped(Self.standing(in: window.win.frame, side: side, onTop: true)) }
            else if let screen { target = flipped(Self.standing(in: screen.visible, side: side, onTop: false)) }
            else if let id = args["sticker"] as? String, !id.isEmpty {
                guard let frame = boardCapability.frame(id) else { answer(false, "That sticker is not in view here."); return }
                target = Errands.beside(frame)
            }
            if wasHiding { stopHiding() }
            guard let target else { answer(true, wasHiding ? "You come out where you hid." : "You stay where you are: name a window, a screen or a sticker to go to."); return }
            dropPerformance(); pastime = nil
            let scene = (args["scene"] as? String)?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""
            let seconds = (args["seconds"] as? NSNumber).map(\.doubleValue).flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
            guard let goTo else { answer(false, "Movement is unavailable."); return }
            goTo(target, scene, scene.isEmpty ? 0 : seconds) { [weak self] ok, message in
                guard self?.turn == mine else { answer(false, "Request superseded."); return }
                answer(ok, message)
            }
        }
    }
    // Where it stands to go to a window or a screen (counted from the top left): at its bottom edge, in the middle or
    // toward the side named; "top": on a window's top edge, or near a screen's top.
    static func standing(in box: CGRect, side: String?, onTop: Bool) -> CGPoint {
        let x = side == "left" ? box.minX + 90 : side == "right" ? box.maxX - 90 : box.midX
        let y = side == "top" ? (onTop ? box.minY : box.minY + mascotHeight + 20) : box.maxY - 8
        return CGPoint(x: x, y: y)
    }
    // From the top left of the main screen to AppKit's points, which count up from its bottom.
    func flipped(_ p: CGPoint) -> NSPoint { NSPoint(x: p.x, y: (desktopScreens().first?.frame.maxY ?? 0) - p.y) }

    // It walks to the spot, then hides there. Told once it is there (or why it isn't).
    // "turn": the turn that asked; a stop, or another request or move meanwhile, and it doesn't hide after all.
    func hide(at spot: Spot, more: Bool, words: String, note: String = "", tellAfter: Double?, turn asked: Int, answer: @escaping (Bool, String) -> Void) {
        let wasHiding = hiding != nil
        if wasHiding { stopHiding(keepCards: true) }
        dropPerformance(); pastime = nil
        let told = "You hide \(words)\(note): \(more ? "more" : "only a little") of you shows. You are told if you are found or your hiding place gives you away"
            + (tellAfter.map { ", and after \(Errands.secondsWords($0)) if you are still hidden" } ?? "") + "."
        let number = lookNumber, inTurn = busy
        let start = { [weak self] in
            guard let self else { return }
            hidingSoon = false
            hiding = Hiding(spot: spot, more: more, words: words, tellAfter: tellAfter, since: Date())
            typing = false           // its cloud goes, and the line in it
            lineMisses = 0; lineChecked = Date()
            record(["event": "local", "kind": spot.line != nil ? "hiding by a line" : "hiding"])
        }
        guard let walkTo else { start(); answer(true, told); return }
        hidingSoon = true      // cards still wait while it walks to its new place
        hideWalk += 1; let walk = hideWalk
        if let waiting = afterWords { afterWords = nil; waiting() }      // an earlier hide still waiting for its words: told it didn't hide
        // A walk that ends early lets the cards out, unless another walk to hide took its place.
        let notThere = { [weak self] in guard let self, hideWalk == walk else { return }; hidingSoon = false; releaseHeldCards() }
        let setOff = { [weak self] in
            guard let self else { return }
            guard turn == asked, lookNumber == number, hideWalk == walk, !inTurn || busy else {      // a turn that failed meanwhile: no hide
                notThere(); answer(false, "You were stopped or moved before you set off, so you don't hide."); return
            }
            if let why = walkTo(flipped(spot.standing), { [weak self] arrived in
                guard let self else { return }
                guard arrived, turn == asked, lookNumber == number else {
                    notThere(); answer(false, "You didn't get there: you were stopped or moved on the way, so you don't hide."); return
                }
                start(); answer(true, told)
            }) { notThere(); answer(false, wasHiding ? "You came out where you hid, but can't walk on (\(why)), so you don't hide again." : "You stay where you are (\(why)), so you don't hide.") }
        }
        // Words said before the hide ("close your eyes") are heard first, then the seeker's eyes are shut a moment
        // (afterWordsPause, the user's 2 s) before it sets off, so they don't see where it goes. Words
        // still held for the end of their sentence are said now: the next text block, which would send them, comes only
        // after this hide. Words shown with no voice get the same moment. A hide waiting for them gives way to a newer one.
        if !silentTurn && !silentReply { speaker.flush() }
        if speaking { afterWords = setOff }
        else if busy && !text.isEmpty && !silentReply { afterWords = setOff; pauseAfterWords() }
        else { setOff() }
    }

    // MARK: While it hides; called a few times a second.
    func play(now: Date) {
        if let until = resultShownUntil, now > until, !speaking { resultShownUntil = nil; if !busy && !awake && !urgent { text = "" } }      // not while it is still being said
        tellHiding()
        guard var h = hiding else { return }
        guard let hiddenAt = h.hiddenAt else {       // it sinks out of sight, then only the peek shows
            guard now.timeIntervalSince(h.since) >= Hiding.sinking else { return }
            h.hiddenAt = now; hiding = h
            peek = Peek(spot: h.spot, more: h.more, since: now)
            return
        }
        guard var shown = peek else { stopHiding(); return }
        let after = now.timeIntervalSince(hiddenAt)
        let sight = HidingPlaces.check(shown.spot, windows: windowList(), stillExists: windowExists)
        if sight == .caught { comeOut("Your hiding place gave you away: the window you hid behind was moved or closed, \(Errands.secondsWords(after)) after you hid (\(h.words)). You are in view there now."); return }
        if shown.spot.line != nil { checkLine(shown.spot, now: now, after: after) }
        shown.covered = sight == .covered
        if shown != peek { peek = shown }
        if let t = h.tellAfter, now.timeIntervalSince(h.tellFrom ?? hiddenAt) >= t {
            h.tellAfter = nil; h.tellFrom = nil; hiding = h
            let still = "You have been hidden \(h.words) for \(Errands.secondsWords(after)), and nobody has found you yet."
            // A card for a grown-up holds the turn, so the assistant couldn't answer: it comes out, and the card shows.
            if !heldCards.isEmpty { comeOut(still + " An approval card was waiting for a grown-up, so you came out and it shows now.") }
            else { hidingNews.append(still) }
        }
    }
    // The seeker clicked the piece that sticks out.
    func found(now: Date = Date()) {
        guard let h = hiding, let at = h.hiddenAt else { return }
        comeOut("The user found you: they clicked you where you hid (\(h.words)), \(Errands.secondsWords(now.timeIntervalSince(at))) after you hid.")
    }
    // It comes out where it hid, and the assistant is told why.
    func comeOut(_ news: String) { stopHiding(); hidingNews.append(news); tellHiding() }
    // It comes out where it hid, untold (Esc, called, the screen locked or asleep). Words of the turn that were only heard go.
    // keepCards: it hides again at once, so the cards held meanwhile go on waiting.
    // Not to hide again: on its way to a hiding place, it stops there; a look for lines is dropped.
    func stopHiding(keepCards: Bool = false) {
        if !keepCards { lookNumber += 1; if hidingSoon { stopWalking() }; if let waiting = afterWords { afterWords = nil; waiting() } }     // a hide still waiting for its words is told at once
        guard hiding != nil else { return }
        if keepCards { hidingSoon = true }
        hiding = nil; peek = nil; text = ""; unread = false
    }
    // What happened while it hid, told in an event of its own as soon as nothing else is going on; a request that comes
    // first carries it (deliverRequest).
    func tellHiding() {
        guard !hidingNews.isEmpty else { return }
        if hidingNews.count > 3 { hidingNews = Array(hidingNews.suffix(3)) }
        if happened("hiding", hidingNews.joined(separator: " ")) { hidingNews = [] }
    }

    // Two pictures a moment apart, and the lines that are in both, for hiding by one.
    // Nil: another move came meanwhile.
    func lookForLines(_ then: @escaping ([Spot]?) -> Void) {
        lookNumber += 1
        let number = lookNumber, screens = screenAreas()
        Task {
            var found: [Spot] = []
            if number == lookNumber, ScreenLook.chosen, let first = await lookAtScreen() {
                try? await Task.sleep(for: .milliseconds(500))
                if number == lookNumber, ScreenLook.chosen, let second = await lookAtScreen() {
                    found = await Task.detached { ScreenEdges.steady(first: first, second: second, screens: screens) }.value
                }
            }
            guard number == lookNumber, ScreenLook.chosen else { then(nil); return }
            record(["event": "local", "kind": found.isEmpty ? "no lines found" : "lines found"])
            then(found)
        }
    }
    // Now and then: is the line still there? Gone twice running means it was scrolled or moved away.
    func checkLine(_ spot: Spot, now: Date, after: Double) {
        guard ScreenLook.chosen else { comeOut("Screen line hiding was switched off."); return }
        guard !checkingLine, now.timeIntervalSince(lineChecked) >= Self.lineEvery else { return }
        checkingLine = true; lineChecked = now
        let number = lookNumber
        Task {
            guard number == lookNumber, ScreenLook.chosen, peek?.spot == spot else { checkingLine = false; return }
            let pictures = await lookAtScreen()
            checkingLine = false
            guard ScreenLook.chosen, number == lookNumber, hiding?.hiddenAt != nil, peek?.spot == spot, let pictures, let there = ScreenEdges.check(spot, in: pictures) else { return }
            lineMisses = there ? 0 : lineMisses + 1
            if lineMisses >= 2, let h = hiding { comeOut("Your hiding place gave you away: the line you hid by is gone from the screen, \(Errands.secondsWords(after)) after you hid (\(h.words)). You are in view there now.") }
        }
    }
    func sleepNowForTests() { sleep(); busy = false; resultShownUntil = nil }

    // A game Claude asked for (catch me): it starts when the reply ends.
    func playSoon(_ name: String) -> Bool {
        guard name == "catch_me", busy else { return false }
        pendingGame = name
        // Only the game speaks from here on: no act of Claude's own.
        speaker.stop(); silentTurn = true; dropPerformance(); text = ""
        return true
    }
}
