// One rule for acts (the design's "an act is performed where it happens"): a sticker added,
// changed or taken off, a drawing on the screen, a thing pointed at, each by a tool of the assistant's.
// The creature goes there in a second at most, traces marks with its pencil or plays the scene the
// tool names there: the tool's own unless the assistant named another, for as long as the assistant said, else once
// through (a scene that ends plays again until then). A new act ends the scene, and it goes on to that one: the body
// catches up. Not looking (nobody at the Mac, a game, a chase, a drag, "Reduce motion"), the change has shown and it
// stays where it is. Afterwards it stays where it finished, and that is where it is found after
// a restart too.
import AppKit
import Combine

@MainActor final class Errands {
    // Where it stands (its anchor), the scene it plays there by name, and for how long (nil: once through; 0: none).
    // An errand may be a few acts in turn (a sticker carried): `carrying` is told where its hands are
    // at each step of the walk (its anchor and which way it faces), `arrived` once it is there, and it stands `linger`
    // seconds before going on; the scene is played only at the last act.
    struct Act {
        var strokes: [Int] = []
        var at: NSPoint; var scene: String; var seconds: Double? = nil
        var carrying: ((NSPoint, Int) -> Void)? = nil, arrived: (() -> Void)? = nil, linger: Double = 0
    }

    private let model: Model
    private let anchor: () -> NSPoint, move: (NSPoint) -> Void
    private var queue: [Act] = [], running = false, stopped = false, scene: Task<Void, Never>?
    private var pace = speed                         // how fast the walk under way goes (walking into the room is slower)
    private var arrived: ((Bool) -> Void)?          // a walk the assistant asked for (`move`): told once there, or not
    private var generation = 0                       // each errand's own number: a newer one replaces the one under way
    private var ended: (() -> Void)?                 // the errand's end, however it ends (done, cut short, replaced)
    // Stickers' errands wait their turn behind the sticker errand under way (several stickers changed in
    // one answer are each visited); anything else replaces the lot. Each is ended once, however it ends.
    private var line: [(acts: [Act], ended: (() -> Void)?, began: (() -> Void)?)] = []
    private var joinable = false
    // Each unfinished drawing retains its original arrival (including any wipe)
    // and its mark ids. A newer errand can take the body without taking the ink.
    private var drawings: [Act] = []
    lazy var length: (Mood) -> Double? = { [unowned model] in model.sceneSeconds($0) }      // a scene's own length (tests give one)
    private var watching: AnyCancellable?

    static let speed = 900.0            // points a second
    static let longest = 1.0            // a walk lasts a second at most (the plan)

    init(model: Model, anchor: @escaping () -> NSPoint, move: @escaping (NSPoint) -> Void) {
        self.model = model; self.anchor = anchor; self.move = move
        // Hiding, a chase, leaving or a new request ends an act at once (a drag ends it from the window): however long
        // the assistant said, an act belongs to its request.
        watching = Publishers.Merge4(model.$hiding.map { $0 != nil }, model.$chase.map { $0 != nil }, model.$leftAt.map { $0 != nil },
                                     model.$busy.removeDuplicates().dropFirst())
            .sink { [weak self] unavailable in
                if unavailable { self?.pause() }
                else { DispatchQueue.main.async { [weak self] in self?.resumeDrawing() } }
            }
    }

    var idle: Bool { !running }          // no walk or act under way
    private var interrupted: Bool { model.hiding != nil || model.chase != nil || model.dragging || model.leftAt != nil }
    // Why it stays where it is now, by name: nil, it may act. Not over a performance the conversation chose: the change just shows.
    // "asked": a movement the assistant asked for (`move`) in answer to the user, who is there even with the keys untouched.
    // "change": it goes to something it changes (a sticker, a drawing): that is physics, not a choice,
    // so a scene the conversation chose earlier gives way to it, and it goes whether or not anyone is at the keys.
    var whyStays: String? { whyStays(asked: false) }
    func whyStays(asked: Bool, change: Bool = false) -> String? {
        let now = Date(), performing = !change && !model.stagedNow && (model.sceneNow(at: now) != nil || (model.askedMood.map { now < $0.until } ?? false))
        return model.hiding != nil ? "you are hiding" : model.chase != nil ? "a chase is on" : model.dragging ? "the user is dragging you"
            : model.leftAt != nil ? "you are leaving" : performing ? "you are performing a scene" : !asked && !change && !model.userPresent() ? "nobody is at the Mac"
            : model.reduceMotion() ? "Reduce motion is on" : nil
    }
    var mayAct: Bool { whyStays == nil }
    // A scene it can play where it acts: one of the character's that the app itself calls by name, with a length.
    func playable(_ name: String) -> Mood? { Mood(rawValue: name.lowercased()).flatMap { (length($0) ?? 0) > 0 ? $0 : nil } }

    // The change has shown already; the creature goes there, if it may. False: it stays where it is. Only the newest
    // act waits: the ones before it have shown, and the creature goes straight on to this one.
    @discardableResult func go(_ act: Act, asked: Bool = false) -> Bool { go([act], asked: asked) }
    // Its acts in turn; `ended` is called once when the errand is over, whichever way (also when it never set off).
    @discardableResult func go(_ acts: [Act], asked: Bool = false, change: Bool = false, ended: (() -> Void)? = nil) -> Bool {
        guard !acts.isEmpty, whyStays(asked: asked, change: change) == nil else { ended?(); return false }
        settle(false); finish(); endLine(); joinable = false; model.actTakesOver(change: change)
        generation += 1; queue = acts; self.ended = ended; scene?.cancel(); stopped = false; pace = Self.speed
        if !running { running = true; Task { await run() } }
        return true
    }
    private func finish() { let done = ended; ended = nil; done?() }
    private func endLine() { let waiting = line; line = []; waiting.forEach { $0.ended?() } }
    // A sticker's errand: behind the sticker errands under way, in the order asked. How many are before it (0: it sets
    // off now, and `began` is called then too); nil when it stays (ended at once).
    @discardableResult func join(_ acts: [Act], ended: (() -> Void)? = nil, began: (() -> Void)? = nil) -> Int? {
        if running, joinable, !stopped, !interrupted, arrived == nil, !acts.isEmpty { line.append((acts, ended, began)); return line.count }
        guard go(acts, change: true, ended: ended) else { return nil }
        joinable = true; began?()
        return 0
    }
    // The drawing itself always needs the pencil. The tool can choose an extra gesture
    // after the strokes, including none, independently of tracing.
    func draw(_ indices: [Int], scene: String, seconds: Double?, begin: @escaping () -> Void) -> String {
        let board = model.whiteboard
        let marks = indices.compactMap { board.marks.indices.contains($0) ? board.marks[$0] : nil }
        guard let first = marks.first else { begin(); return "" }
        let tip = model.pencilFilm()?.drawingTip ?? Whiteboard.pen
        let start = board.position(for: first, progress: 0, tip: tip)
        var began = false
        let arrive = {
            guard !began else { return }
            began = true
            begin()
        }
        let act = Act(strokes: marks.map(\.id), at: start, scene: scene, seconds: seconds, arrived: arrive)
        if model.reduceMotion() {
            arrive()
            board.finishTracing(Set(act.strokes))
            return stays(change: true)
        }
        drawings.append(act)
        if interrupted { return "Drawing paused until you can move again." }
        return goTold(act, change: true)
    }

    // The same, told to the assistant in its tool's answer: what the creature does there, or why it stays.
    func goTold(_ act: Act, asked: Bool = false, change: Bool = false, ended: (() -> Void)? = nil) -> String {
        guard go([act], asked: asked, change: change, ended: ended) else { return stays(asked: asked, change: change) }
        return told(act)
    }
    func stays(asked: Bool = false, change: Bool = false) -> String { "You stay where you are (\(whyStays(asked: asked, change: change) ?? "you may not move now"))" + (asked ? "." : ": the change has shown.") }
    // What it does there, in words for the assistant: "You walk there" and the scene, or what it does instead.
    func told(_ act: Act, doing: String = "You walk there") -> String {
        if !act.strokes.isEmpty { return "\(doing) and draw the marks in order." }
        if act.seconds == 0 { return "\(doing) and play no scene." }
        guard let mood = playable(act.scene) else { return "\(doing), but \"\(act.scene)\" is not a scene you can play where you act (only those the app calls by name, as penning, working, writing, reading, celebrating or dancing), so you play none." }
        let once = length(mood) ?? 0
        return act.seconds.map { "\(doing) and play \(mood.rawValue) for \(Self.secondsWords($0))\($0 > once ? ", again from its start each \(Self.secondsWords(once))" : "")." }
            ?? "\(doing) and play \(mood.rawValue) once through (\(Self.secondsWords(once)))."
    }
    // How long the act's scene plays there (nil when none does).
    func playing(_ act: Act) -> Double? {
        guard act.seconds != 0, let mood = playable(act.scene), let once = length(mood) else { return nil }
        return act.seconds ?? once
    }
    static func secondsWords(_ s: Double) -> String { String(format: s < 10 ? "%.1f s" : "%.0f s", s) }
    func pause() { queue = []; scene?.cancel(); stopped = true; settle(false); finish(); endLine() }
    func stop() {
        pause()
        if !drawings.isEmpty { model.whiteboard.cancelUnstarted(Set(drawings.flatMap(\.strokes))) }
        drawings.removeAll()
    }
    func resumeDrawing() {
        guard !running, !interrupted, !model.busy else { return }
        let board = model.whiteboard
        while !drawings.isEmpty {
            var act = drawings[0]
            let ids = Set(act.strokes)
            guard let next = board.showing.first(where: { ids.contains($0.id) && ($0.progress ?? 0) < 1 }) else {
                drawings.removeFirst()
                continue
            }
            if model.reduceMotion() {
                act.arrived?()
                board.finishTracing(ids)
                drawings.removeFirst()
                continue
            }
            act.at = board.position(for: next, progress: next.progress ?? 0, tip: model.pencilFilm()?.drawingTip ?? Whiteboard.pen)
            _ = go([act], change: true)
            return
        }
    }
    // A movement the assistant asked for: it walks there, a second at most, plays nothing, and is told once
    // it is there (true) or was stopped on the way (false). Nil: it goes; else why it stays. With Reduce motion on it
    // doesn't walk: it is there at once (the design: nothing walks then).
    func walk(to at: NSPoint, pace: Double = speed, then done: @escaping (Bool) -> Void) -> String? {
        if model.reduceMotion() && model.hiding == nil && model.chase == nil && !model.dragging && model.leftAt == nil { settle(false); move(at); done(true); return nil }
        if let why = whyStays(asked: true) { return why }
        settle(false); finish(); endLine(); joinable = false; model.actTakesOver()
        generation += 1; queue = [Act(at: at, scene: "", seconds: 0)]; arrived = done; scene?.cancel(); stopped = false; self.pace = pace
        if !running { running = true; Task { await run() } }
        return nil
    }
    private func settle(_ there: Bool) { let done = arrived; arrived = nil; done?(there) }

    private func run() async {
        while !interrupted, !stopped {
            if queue.isEmpty {          // this errand is done: the next sticker's in line, if any
                guard arrived == nil, !line.isEmpty else { break }
                finish()
                guard whyStays(asked: false, change: true) == nil else { break }        // it may not act now (hiding, Reduce motion...): the rest just show
                model.actTakesOver(change: true)
                let next = line.removeFirst()
                generation += 1; queue = next.acts; ended = next.ended; pace = Self.speed; next.began?()
                if queue.isEmpty { continue }
            }
            let act = queue.removeFirst(), errand = generation
            await walk(to: act.at, carrying: act.carrying, errand: errand)
            guard errand == generation else { continue }                                    // a newer errand: on to it
            if interrupted || stopped { break }
            if queue.isEmpty && arrived != nil { model.errandMood = nil; settle(true); continue }
            if !act.strokes.isEmpty {
                // Rendering a cold penning film overlaps the walk. Allow a short wait if already nearby.
                let deadline = Date().addingTimeInterval(0.35)
                while model.pencilFilm() == nil && Date() < deadline && !stopped && !interrupted && generation == errand {
                    try? await Task.sleep(for: .milliseconds(16))
                }
                guard !stopped, !interrupted, generation == errand else { continue }
                let film = model.pencilFilm()
                let ids = Set(act.strokes)
                guard model.whiteboard.showing.contains(where: { ids.contains($0.id) }) else { continue }
                act.arrived?()
                await trace(act, film: film, errand: errand)
                if !model.whiteboard.showing.contains(where: { ids.contains($0.id) && ($0.progress ?? 0) < 1 }) {
                    drawings.removeAll { $0.strokes == act.strokes }
                }
                if !stopped, !interrupted, act.scene != "penning", act.scene != "none", errand == generation {
                    await play(act.scene, for: act.seconds, errand: errand)
                }
                continue
            }
            act.arrived?()
            if act.linger > 0 {
                model.errandMood = nil
                let t = Task { _ = try? await Task.sleep(for: .seconds(act.linger)) }
                scene = t; await t.value; scene = nil
                guard errand == generation, !t.isCancelled else { continue }
            }
            if queue.isEmpty { await play(act.scene, for: act.seconds, errand: errand) }
        }
        settle(false); finish(); endLine(); joinable = false
        scene = nil; queue = []; model.errandMood = nil; model.errandScene = nil; running = false
        resumeDrawing()
        if !Model.underTest { let at = anchor(); UserDefaults.standard.set([at.x, at.y], forKey: "mascotAt") }      // where it stopped, even cut short
    }

    private func trace(_ act: Act, film: Film?, errand: Int) async {
        let tip = film?.drawingTip ?? Whiteboard.pen
        let board = model.whiteboard, ids = Set(act.strokes)
        let marks = board.marks.filter { ids.contains($0.id) && $0.gone == nil }
        guard !marks.isEmpty else { return }
        let times = marks.map { $0.mark.traceTime(in: $0.display.size) }
        let total = times.reduce(0, +)
        let requested = act.scene == "penning" ? act.seconds ?? total : total
        let scale = max(1, requested / total)
        model.record(["event": "act", "kind": "tracing", "turn": model.turn, "times": marks.count,
                      "scene": model.logName(act.scene), "detail": film?.penTip == nil ? "legacy pencil" : "pencil"])
        model.errandMood = .penning
        model.tracingPose = film?.frames[0]
        defer {
            board.tracingID = nil
            if model.reduceMotion() { board.finishTracing(ids) }
            model.tracingPose = nil
            if !model.dragging { move(anchor()) }
        }
        board.prepareTracing(ids)
        for (mark, time) in zip(marks, times) {
            guard errand == generation, !stopped, !interrupted, !model.reduceMotion() else { return }
            let from = mark.progress ?? 0
            guard from < 1 else { continue }
            if mark.id != marks.first?.id {
                let start = board.position(for: mark, progress: from, tip: tip)
                await walk(to: start, errand: errand)
            }
            guard errand == generation, !stopped, !interrupted else { return }
            model.errandMood = .penning
            board.tracingID = mark.id
            let start = ProcessInfo.processInfo.systemUptime, duration = time * scale
            while errand == generation && !interrupted && !stopped && !model.reduceMotion() {
                let fraction = min(1, from + (ProcessInfo.processInfo.systemUptime - start) / duration)
                guard let at = board.trace(mark.id, progress: fraction, tip: tip) else { break }
                move(at)
                if fraction >= 1 { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }

    // The scene from its start, for as long as the assistant said, else once through; one that ends before then
    // plays again from its start. A scene the character doesn't have, or whose length isn't known, is not played.
    private func play(_ name: String, for wanted: Double?, errand: Int) async {
        guard let mood = playable(name), let once = length(mood), once > 0, wanted ?? once > 0, !interrupted, !stopped else { return }
        let end = Date().addingTimeInterval(wanted ?? once)
        while !interrupted, !stopped, errand == generation, case let left = end.timeIntervalSinceNow, left > 0 {      // a newer act: on to it
            model.errandMood = mood; model.errandScene = (mood, Date())
            let t = Task { _ = try? await Task.sleep(for: .seconds(min(once, left))) }
            scene = t; await t.value; scene = nil
            if t.isCancelled { break }
        }
    }

    // Runs there, a second at most.
    private func walk(to target: NSPoint, carrying: ((NSPoint, Int) -> Void)? = nil, errand: Int) async {
        let start = anchor(), distance = hypot(target.x - start.x, target.y - start.y)
        carrying?(start, model.walkDir)
        guard distance > 4, !interrupted else { return }
        model.errandMood = .running; model.errandScene = nil; model.walkDir = target.x < start.x ? -1 : 1
        let duration = Self.walkTime(distance, pace: pace), began = Date()
        while !interrupted && !stopped {
            let t = min(1, Date().timeIntervalSince(began) / duration)
            let eased = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
            if errand != generation { break }          // a newer act: it turns there from where it is (or where that act put it)
            move(NSPoint(x: start.x + (target.x - start.x) * eased, y: start.y + (target.y - start.y) * eased))
            carrying?(anchor(), model.walkDir)
            if t >= 1 { break }
            try? await Task.sleep(for: .milliseconds(16))
        }
    }
    static func walkTime(_ distance: Double, pace: Double = speed) -> Double { min(longest, distance / pace) }

    // Where it stands to work on a sticker: beside it, on the side with room, feet at the sticker's bottom.
    static func beside(_ note: NSRect, on screen: NSRect) -> NSPoint {
        let left = note.minX - 30, right = note.maxX + 30
        let x = left - 80 >= screen.minX ? left : min(right, screen.maxX - 80)
        return NSPoint(x: x, y: max(screen.minY, note.minY + 6))
    }
    // Beside a sticker, on the screen it is on.
    static func beside(_ note: NSRect) -> NSPoint {
        beside(note, on: (NSScreen.screens.first { $0.frame.intersects(note) } ?? NSScreen.main)?.visibleFrame ?? note)
    }
}
