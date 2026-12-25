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
    // Each leg is within one rectangular display. Crossing at the middle of
    // the shared edge keeps a carried object out of gaps between offset screens.
    static func route(from start: CGPoint, to end: CGPoint, screens: [CGRect]) -> [CGPoint]? {
        guard [start.x, start.y, end.x, end.y].allSatisfy({ $0.isFinite }) else { return nil }
        if screens.isEmpty { return Model.underTest ? [end] : nil }
        var pending = screens.indices.filter { screens[$0].insetBy(dx: -0.01, dy: -0.01).contains(start) }.map { ($0, [CGPoint]()) }
        // Its feet can be past an edge (dropped low, leaning to a drawing): it sets off from the nearest screen.
        if pending.isEmpty, let near = screens.indices.min(by: { far(start, screens[$0]) < far(start, screens[$1]) }) { pending = [(near, [])] }
        var visited = Set(pending.map { $0.0 })
        while !pending.isEmpty {
            let (i, path) = pending.removeFirst(), screen = screens[i]
            if screen.insetBy(dx: -0.01, dy: -0.01).contains(end) { return path + [end] }
            for j in screens.indices where !visited.contains(j) {
                let next = screens[j]
                let x = max(screen.minX, next.minX), y = max(screen.minY, next.minY)
                let width = min(screen.maxX, next.maxX) - x, height = min(screen.maxY, next.maxY) - y
                guard width >= 0, height >= 0, max(width, height) >= 80 else { continue }
                let seam = CGRect(x: x, y: y, width: width, height: height)
                pending.append((j, path + [CGPoint(x: seam.midX, y: seam.midY)]))
                visited.insert(j)
            }
        }
        return nil
    }

    // Where it stands (its anchor), the scene it plays there by name, and for how long (nil: once through; 0: none).
    // An errand may be a few acts in turn (a sticker carried): `carrying` is told where its hands are
    // at each step of the walk (its anchor and which way it faces), `arrived` once it is there, and it stands `linger`
    // seconds before going on; the scene is played only at the last act.
    struct PointJob {
        let aim: HandTool.Aim, display: CGRect
        let revision: Int
        let stillThere: () async -> Bool
        let reached: () -> Void
    }
    struct Writing {
        let seconds: Double
        let frame: () -> CGRect?
        let reveal: (CGFloat) -> Void
    }
    struct Act {
        var pointing: PointJob?
        var strokes: [Int] = []
        var requiresCleared: Set<Int> = []
        var eraseRevision: Int? = nil
        var erasing: Bool { eraseRevision != nil }
        var at: NSPoint; var scene: String; var seconds: Double? = nil
        var carrying: ((NSPoint, Int) -> Void)? = nil, arrived: (() -> Void)? = nil, linger: Double = 0
        var writing: Writing?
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
    private var watching: AnyCancellable?, sharing: AnyCancellable?

    nonisolated static let speed = 900.0            // points a second
    static let longest = 1.0            // a walk lasts a second at most (the plan)

    init(model: Model, anchor: @escaping () -> NSPoint, move: @escaping (NSPoint) -> Void) {
        self.model = model; self.anchor = anchor; self.move = move
        // Hiding, a chase, leaving or a new request ends an act at once (a drag ends it from the window): however long
        // the assistant said, an act belongs to its request.
        sharing = model.$presenting.removeDuplicates().dropFirst().sink { [weak self] hidden in
            if hidden { self?.pause() }
            else { DispatchQueue.main.async { [weak self] in self?.resumeDrawing() } }
        }
        watching = Publishers.Merge4(model.$hiding.map { $0 != nil }, model.$chase.map { $0 != nil }, model.$leftAt.map { $0 != nil },
                                     model.$busy.removeDuplicates().dropFirst())
            .sink { [weak self] unavailable in
                if unavailable { self?.pause() }
                else { DispatchQueue.main.async { [weak self] in self?.resumeDrawing() } }
            }
    }

    var idle: Bool { !running }          // no walk or act under way
    private var acting: Act?             // the act under way
    // The screens a switch of desktop would take the ground from: where it stands (while tracing, the screen drawn
    // on: its feet may be below that one's edge), and where its acts take it.
    var displaysInUse: Set<UInt32>? {
        let board = model.whiteboard, all = board.displays()
        func display(_ p: NSPoint) -> UInt32? {
            all.min { a, b in Self.far(p, a.frame) < Self.far(p, b.frame) }?.id
        }
        let acts = (running ? acting.map { [$0] } ?? [] : []) + queue + line.flatMap(\.acts)
        var ids = Set<UInt32>()
        let own = model.tracingDisplay.flatMap { frame in all.first { $0.frame == frame }?.id } ?? display(anchor())
        guard let own else { return nil }
        ids.insert(own)
        for act in acts {
            let inked = board.marks.filter { act.strokes.contains($0.id) }.compactMap(\.displayID)
            if inked.isEmpty { display(act.at).map { _ = ids.insert($0) } } else { ids.formUnion(inked) }
        }
        return ids
    }
    nonisolated private static func far(_ p: NSPoint, _ r: NSRect) -> Double {
        hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY))
    }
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
    @discardableResult func go(_ act: Act, asked: Bool = false, change: Bool = false) -> Bool { go([act], asked: asked, change: change) }
    // Its acts in turn; `ended` is called once when the errand is over, whichever way (also when it never set off).
    @discardableResult func go(_ acts: [Act], asked: Bool = false, change: Bool = false, ended: (() -> Void)? = nil) -> Bool {
        guard !acts.isEmpty, whyStays(asked: asked, change: change) == nil else { ended?(); return false }
        settle(false); finish(); endLine(); joinable = false; model.actTakesOver(change: change)
        generation += 1; queue = acts; self.ended = ended; scene?.cancel(); stopped = false; pace = Self.speed
        if !running { running = true; Task { await run() } }
        return true
    }
    // On its way to where a drawing will begin. Only when it has nothing else to do; the drawing itself takes over from there.
    func ahead(to at: CGPoint) {
        guard !running, drawings.isEmpty, whyStays(asked: false, change: true) == nil else { return }
        _ = model.pencilFilm()     // the grip is made ready meanwhile
        go(Act(at: at, scene: "none", seconds: 0), change: true)
    }
    private func finish() { let done = ended; ended = nil; done?() }
    private func endLine() { let waiting = line; line = []; waiting.forEach { $0.ended?() } }
    // A sticker's errand: behind the sticker errands under way, in the order asked. How many are before it (0: it sets
    // off now, and `began` is called then too); nil when it stays (ended at once).
    @discardableResult func join(_ acts: [Act], ended: (() -> Void)? = nil, began: (() -> Void)? = nil) -> Int? {
        if acts.contains(where: { $0.writing != nil }) { _ = model.pencilFilm() }
        // Rehearse the whole pickup-to-release sequence before lifting anything.
        let frames = model.whiteboard.displays().map(\.frame)
        var from = anchor()
        for act in acts {
            guard Self.route(from: from, to: act.at, screens: frames) != nil else { ended?(); return nil }
            from = act.at
        }
        if running, joinable, !stopped, !interrupted, arrived == nil, !acts.isEmpty { line.append((acts, ended, began)); return line.count }
        guard go(acts, change: true, ended: ended) else { return nil }
        joinable = true; began?()
        return 0
    }
    // Report success only once the hand reaches the requested control.
    // A replacement or an interruption still completes the original tool.
    func point(_ target: CGRect, display: CGRect, seconds: Double,
               stillThere: @escaping () async -> Bool, done: @escaping (Bool) -> Void) {
        guard !model.buddyHidden, !model.whiteboard.hidden,
              let aim = HandTool.Aim(target: target, display: display, left: anchor().x > target.midX) else {
            done(false); return
        }
        var answered = false
        func reply(_ success: Bool) { if !answered { answered = true; done(success) } }
        let job = PointJob(aim: aim, display: display, revision: model.bodyRevision,
                           stillThere: stillThere, reached: { reply(true) })
        _ = model.pencilFilm()     // Prepare the grip during travel.
        let act = Act(pointing: job, at: aim.at, scene: "none", seconds: min(10, max(0.5, seconds)))
        go([act], asked: true, change: true, ended: { reply(false) })
    }

    private func putAway() {
        guard let tool = model.heldTool else { return }
        if tool.fits(model) { tool.kind.stow(tool.owner, left: tool.left) }
        model.heldTool = nil
        if model.errandMood == .penning { model.errandMood = nil }
    }

    private func indicate(_ job: PointJob, seconds: Double, errand: Int) async {
        func active() -> Bool {
            !stopped && !interrupted && generation == errand && !model.reduceMotion() &&
            !model.whiteboard.hidden && model.heldTool?.fits(model) == true &&
            job.revision == model.bodyRevision
        }
        guard active(), anchor() == job.aim.at, await job.stillThere(), active() else { return }
        let deadline = Date().addingTimeInterval(0.35)
        while model.pencilFilm() == nil && Date() < deadline && active() {
            try? await Task.sleep(for: .milliseconds(16))
        }
        guard active(), anchor() == job.aim.at, model.shows(.penning), let hand = model.pencilFilm()?.workingHand,
              hand.point.x != 0, var tool = model.heldTool else { return }
        let aim = job.aim, stance = aim.stance(for: hand.point)
        tool.left = aim.mirrored != (hand.point.x < 0)
        tool.display = job.display
        tool.pose = hand.body
        tool.tip = hand.point
        model.errandMood = .penning
        model.heldTool = tool
        defer {
            putAway()
            if !interrupted && generation == errand && job.revision == model.bodyRevision { move(aim.at) }
        }
        // Near a display edge, lean into contact from the walkable area.
        func lean(_ step: Int) {
            let t = CGFloat(step) / 6
            move(step == 6 ? stance : CGPoint(x: aim.at.x + (stance.x - aim.at.x) * t,
                                              y: aim.at.y + (stance.y - aim.at.y) * t))
        }
        for step in 0...6 {
            guard active() else { return }
            lean(step)
            try? await Task.sleep(for: .milliseconds(16))
        }
        guard active(), anchor() == stance, let held = model.heldTool, held.kind == .hand,
              let actual = held.contact(at: anchor()) else { return }
        if UsageLog.enabled {
            var check = ContactCheck()
            check.sample(actual, aim.contact)
            if let report = check.report(.point) { model.record(report) }
        }
        guard hypot(actual.x - aim.contact.x, actual.y - aim.contact.y) <= 1 else { return }
        job.reached()
        let until = ProcessInfo.processInfo.systemUptime + seconds
        while active() && anchor() == stance && ProcessInfo.processInfo.systemUptime < until {
            try? await Task.sleep(for: .milliseconds(60))
        }
        guard anchor() == stance else { return }
        for step in (0..<6).reversed() {
            guard active() else { return }
            lean(step)
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    // The drawing itself always needs the pencil. The tool can choose an extra gesture
    // after the strokes, including none, independently of tracing.
    func draw(_ indices: [Int], replacing: Set<Int> = [], scene: String, seconds: Double?, begin: @escaping () -> Void) -> String {
        let board = model.whiteboard
        let marks = indices.compactMap { board.marks.indices.contains($0) ? board.marks[$0] : nil }
        guard let first = marks.first else { begin(); return "" }
        let tip = model.pencilFilm()?.drawingTip ?? Whiteboard.pen
        guard model.reduceMotion() || marks.allSatisfy({ board.stroke($0.id, tip: tip) != nil }) else {
            board.cancelUnstarted(Set(marks.map(\.id)))
            return "The pencil cannot reach the whole drawing here. Move the marks inside the visible display."
        }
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
        // A replacement owns the body until erasure finishes. If stopped before
        // first pencil contact, discard the queued replacement, preserving remaining ink.
        let old = replacing.isEmpty ? [] : board.showing.filter { replacing.contains($0.id) }
        if let route = wipeRoute(old, scene: "none", seconds: 0) {
            let ids = Set(act.strokes)
            var replacement = act
            replacement.requiresCleared = replacing
            guard go(route + [replacement], change: true, ended: { [weak self] in
                guard !began else { return }
                board.cancelUnstarted(ids)
                self?.drawings.removeAll { $0.strokes == act.strokes }
            }) else { return "The drawing could not be replaced now." }
            drawings.removeAll { !replacing.isDisjoint(with: $0.strokes) }
            drawings.append(replacement)
            return "Queued a hand wipe before drawing the replacement."
        }
        drawings.append(act)
        if interrupted { return "Drawing paused until you can move again." }
        return goTold(act, change: true)
    }

    private func wipeRoute(_ marks: [Whiteboard.Drawn], scene: String, seconds: Double?) -> [Act]? {
        let board = model.whiteboard
        let ink = marks.filter { ($0.progress ?? 0) > 0 }
        // Walk separately to each mark so crossing displays uses the normal route.
        // A stopped wipe leaves a shorter stroke, never a drawing to auto-resume.
        if !ink.isEmpty, let hand = model.pencilFilm()?.workingHand, hand.point.x != 0,
           marks.allSatisfy({ $0.progress != nil || $0.since == nil }) {
            var acts: [Act] = []
            for mark in ink {
                guard let stroke = board.stroke(mark.id, tip: hand.point) else { return nil }
                let start = stroke.pose(mark.progress ?? 1, mirrored: false).at
                let last = mark.id == ink.last?.id
                acts.append(Act(strokes: [mark.id], eraseRevision: stroke.revision, at: start,
                                scene: last ? scene : "none", seconds: last ? seconds : 0))
            }
            return acts
        }
        return nil
    }

    // Only arrival erases ink. An errand also ends on cancellation or replacement.
    func wipe(at point: CGPoint, scene: String, seconds: Double?, arrived: @escaping () -> Void) -> String? {
        if model.reduceMotion() { arrived(); return "Cleared with Reduce Motion on." }
        let board = model.whiteboard, marks = board.showing
        if let acts = wipeRoute(marks, scene: scene, seconds: seconds) {
            guard go(acts, change: true) else { return nil }
            let ids = Set(marks.map(\.id))
            drawings.removeAll { !ids.isDisjoint(with: $0.strokes) }
            board.cancelUnstarted(ids)
            return "Queued a hand wipe along the existing strokes."
        }
        // No drawing film at all, or one with no point: the ink goes as it arrives.
        let act = Act(at: point, scene: scene, seconds: seconds, arrived: arrived)
        guard go([act], change: true) else { return nil }
        return "Wipe queued for arrival. " + told(act)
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
        guard !running, !interrupted, !model.busy || !model.inkRequests.isEmpty else { return }
        let board = model.whiteboard
        guard !board.hidden else { return }
        drawings.removeAll { act in
            !board.marks.contains { act.strokes.contains($0.id) && $0.gone == nil && ($0.progress ?? 0) < 1 }
        }
        for index in drawings.indices {
            var act = drawings[index]
            let ids = Set(act.strokes)
            guard ids.allSatisfy({ board.live($0) != nil }) else { continue }
            guard let next = board.showing.first(where: { ids.contains($0.id) && ($0.progress ?? 0) < 1 }),
                  board.live(next.id) != nil else { continue }
            if model.reduceMotion() {
                act.arrived?()
                board.finishTracing(ids)
                drawings.remove(at: index)
                return resumeDrawing()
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
            acting = act
            if model.reduceMotion() && joinable { break }
            if !act.strokes.isEmpty, !act.strokes.allSatisfy({ model.whiteboard.live($0) != nil }) { continue }
            let revision = model.bodyRevision
            if !act.requiresCleared.isEmpty && model.whiteboard.marks.contains(where: {
                act.requiresCleared.contains($0.id) && $0.gone == nil && ($0.progress ?? 0) > 0
            }) { queue = []; continue }
            if let revision = act.eraseRevision, revision != model.whiteboard.geometryRevision { queue = []; continue }
            let kind: HandTool? = act.pointing != nil || act.erasing ? .hand : act.strokes.isEmpty ? nil : .pencil
            if let kind { model.heldTool = HeldTool(kind, model: model) }
            if !act.strokes.isEmpty || act.writing != nil { _ = model.pencilSteps() }
            defer { if kind != nil { putAway() } }
            if let job = act.pointing, job.revision != revision { continue }
            if act.carrying != nil || kind != nil || joinable {
                let target = approach(act.at, drawing: !act.strokes.isEmpty)
                guard let path = Self.route(from: anchor(), to: target, screens: model.whiteboard.displays().map(\.frame)) else {
                    model.whiteboard.cancelUnstarted(Set(act.strokes))
                    drawings.removeAll { $0.strokes == act.strokes }
                    queue = []
                    continue
                }
                for point in path {
                    await walk(to: point, carrying: act.carrying, errand: errand)
                    if stopped || interrupted || generation != errand || revision != model.bodyRevision { break }
                }
            } else { await walk(to: act.at, errand: errand) }
            if (revision != model.bodyRevision || (joinable && model.reduceMotion())) && generation == errand { queue = []; continue }
            guard errand == generation else { continue }                                    // a newer errand: on to it
            if interrupted || stopped { break }
            if queue.isEmpty && arrived != nil { model.errandMood = nil; settle(true); continue }
            if let job = act.pointing {
                await indicate(job, seconds: act.seconds ?? 3, errand: errand)
                continue
            }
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
                guard let film, film.contactTip != nil, model.shows(.penning), model.heldTool?.fits(model) == true else {
                    // A cold or missing pen must never let a time-based animation draw by itself.
                    model.whiteboard.cancelUnstarted(ids)
                    drawings.removeAll { $0.strokes == act.strokes }
                    model.record(["event": "act", "kind": "stays", "why": "pencil unavailable"])
                    continue
                }
                if act.erasing && act.eraseRevision != model.whiteboard.geometryRevision { queue = []; continue }
                await trace(act, film: film, errand: errand)
                putAway()
                if !model.whiteboard.marks.contains(where: { ids.contains($0.id) && $0.gone == nil && ($0.progress ?? 0) < 1 }) {
                    drawings.removeAll { $0.strokes == act.strokes }
                }
                if !stopped, !interrupted, !drawings.contains(where: { $0.strokes == act.strokes }), act.scene != "penning", act.scene != "none", errand == generation {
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
            if let writing = act.writing {
                await write(writing, errand: errand, revision: revision)
                guard generation == errand, revision == model.bodyRevision, !stopped, !interrupted else { continue }
                if act.scene == "penning" { continue }
            }
            if queue.isEmpty { await play(act.scene, for: act.seconds, errand: errand) }
        }
        settle(false); finish(); endLine(); joinable = false
        scene = nil; queue = []; model.errandMood = nil; model.errandScene = nil; running = false
        resumeDrawing()
        if !Model.underTest { let at = anchor(); UserDefaults.standard.set([at.x, at.y], forKey: "mascotAt") }      // where it stopped, even cut short
    }

    private func approach(_ p: CGPoint, drawing: Bool) -> CGPoint {
        guard drawing, let frame = model.whiteboard.displays().first(where: {
            $0.frame.insetBy(dx: -0.01, dy: -180).contains(p)
        })?.frame else { return p }
        return CGPoint(x: p.x, y: min(frame.maxY, max(frame.minY, p.y)))
    }

    private func trace(_ act: Act, film: Film, errand: Int) async {
        var contact: ContactCheck? = UsageLog.enabled ? ContactCheck() : nil
        defer { if let report = contact?.report(act.erasing ? .erase : .pencil) { model.record(report) } }
        let hand = act.erasing ? film.workingHand : nil
        guard !act.erasing || hand != nil else { return }
        let tip = hand?.point ?? film.drawingTip, board = model.whiteboard, ids = Set(act.strokes)
        let plans = act.strokes.compactMap { board.stroke($0, tip: tip) }
        guard plans.count == ids.count else {
            if ids.allSatisfy({ board.live($0) != nil }) {
                board.cancelUnstarted(ids)
                drawings.removeAll { $0.strokes == act.strokes }
            }
            return
        }
        let times = plans.map { $0.drawn.mark.traceTime(in: $0.drawn.display.size) }
        let total = times.reduce(0, +)
        let scale = act.scene == "penning" ? max(1, (act.seconds ?? total) / total) : 1
        model.record(["event": "act", "kind": "tracing", "turn": model.turn, "times": plans.count,
                      "scene": model.logName(act.scene), "detail": act.erasing ? "hand" : film.penTip == nil ? "legacy pencil" : "pencil"])
        func lift() {
            board.tracingID = nil
            if var tool = model.heldTool {
                tool.pose = nil; tool.display = nil; tool.tip = nil
                model.heldTool = tool
            }
            model.errandMood = nil
        }
        defer {
            lift()
            if !model.dragging && !interrupted && generation == errand {
                let p = anchor()
                if let display = plans.last?.drawn.display, display.insetBy(dx: -1, dy: -180).contains(p) {
                    let safe = NSScreen.screens.first { $0.frame == display }?.visibleFrame ?? display
                    move(CGPoint(x: min(safe.maxX - 80, max(safe.minX + 80, p.x)), y: min(safe.maxY - 180, max(safe.minY, p.y))))
                } else { move(p) }
            }
        }
        var gait = DrawingSteps()
        if !act.erasing { board.prepareTracing(ids) }
        let end = act.erasing ? 0.0 : 1.0
        for (plan, time) in zip(plans, times) {
            var progress = plan.drawn.progress ?? 0, mirrored = false
            guard progress != end else { continue }
            var last = ProcessInfo.processInfo.systemUptime
            while progress != end {
                guard generation == errand, !stopped, !interrupted, !board.hidden else { return }
                guard model.heldTool?.fits(model) == true else { return }
                if model.reduceMotion() {
                    if act.erasing { board.wipe(ids) } else { act.arrived?(); board.finishTracing(ids) }
                    return
                }
                if board.geometryRevision != plan.revision {
                    if act.erasing { queue = []; return }
                    // A moved target has a new contact point. Rehearse again at the
                    // frozen progress, without waiting for the conversation to end.
                    lift()
                    if let next = board.stroke(plan.drawn.id, tip: tip) {
                        var again = act
                        again.at = next.pose(progress, mirrored: mirrored).at
                        queue.insert(again, at: 0)
                    } else if board.live(plan.drawn.id) != nil {
                        board.cancelUnstarted(ids)
                        drawings.removeAll { $0.strokes == act.strokes }
                    }
                    return
                }
                let now = ProcessInfo.processInfo.systemUptime
                // A stalled frame cannot consume a whole stroke. Lift between
                // the two diagonals of a cross and whenever the grip changes.
                let step = board.tracingID == nil ? 0 : min(0.033, now - last) / (time * scale)
                var next = act.erasing ? max(0, progress - step) : min(1, progress + step)
                let cross = plan.drawn.mark.kind == .cross
                if cross && (progress - 0.5) * (next - 0.5) < 0 { next = 0.5 }
                let pose = plan.pose(next, mirrored: mirrored)
                if board.tracingID == nil || pose.mirrored != mirrored || (cross && (act.erasing ? next == 0.5 && progress > next : progress == 0.5 && next > progress)) {
                    lift()
                    await walk(to: pose.at, errand: errand)
                    guard generation == errand, !stopped, !interrupted else { return }
                    if plan.revision != board.geometryRevision { continue }
                    mirrored = pose.mirrored
                    guard var tool = model.heldTool, tool.fits(model) else { return }
                    tool.display = plan.drawn.display
                    tool.left = mirrored
                    tool.tip = tip
                    tool.pose = hand?.body ?? film.frames[0]
                    model.heldTool = tool
                    model.errandMood = .penning
                }
                let before = anchor()
                let prior = model.tracingPose
                move(pose.at)
                gait.follow(model, grip: film, from: before, to: anchor(), mirrored: mirrored, erasing: act.erasing)
                if contact != nil, let actual = model.heldTool?.contact(at: anchor()) {
                    let display = plan.drawn.display
                    let point = plan.drawn.mark.contact(in: display.size, progress: next)
                    contact?.sample(actual, CGPoint(x: display.minX + point.x, y: display.maxY - point.y),
                                    changed: prior != model.tracingPose)
                }
                guard board.advance(plan, to: next, at: anchor(), mirrored: mirrored, erasing: act.erasing) else {
                    board.cancelUnstarted(ids); drawings.removeAll { $0.strokes == act.strokes }; return
                }
                if board.tracingID == nil {
                    act.arrived?()
                    board.tracingID = plan.drawn.id
                }
                progress = next
                last = ProcessInfo.processInfo.systemUptime
                if next != end { try? await Task.sleep(for: .milliseconds(16)) }
            }
            if act.erasing { board.wipe([plan.drawn.id]) }
            lift()
        }
    }

    // The line a sticker is written along, where it can be seen: at the note's middle on the screen that shows most of it, from
    // the note's left to its right, or to that screen's edge: the body is drawn on one screen at a time.
    struct WritingLine: Equatable { let display: CGRect, from: CGFloat, to: CGFloat, y: CGFloat, left: Bool }
    nonisolated static func line(on note: CGRect, tip: CGPoint, screens: [CGRect]) -> WritingLine? {
        guard let display = most(of: note, among: screens) else { return nil }
        let y = min(display.maxY, max(display.minY, note.midY))
        let from = max(note.minX, display.minX), to = min(note.maxX, display.maxX)
        // Mirrored where its body would stand past the edge.
        return WritingLine(display: display, from: from, to: to, y: y, left: from - tip.x < display.minX || to - tip.x > display.maxX)
    }
    // The screen that shows most of a sticker; nil when none shows any of it.
    nonisolated static func most(of note: CGRect, among screens: [CGRect]) -> CGRect? {
        func area(_ s: CGRect) -> CGFloat { let seen = s.intersection(note); return seen.isNull ? 0 : seen.width * seen.height }
        return screens.max { area($0) < area($1) }.flatMap { area($0) > 0 ? $0 : nil }
    }

    // Move one visible pencil across the actual panel. The clip reads the
    // resulting grip position, including mirroring at the left edge.
    private func write(_ writing: Writing, errand: Int, revision: Int) async {
        guard let frame = writing.frame(), let film = model.pencilFilm(), let tip = film.contactTip,
              model.shows(.penning), let line = Self.line(on: frame, tip: tip, screens: NSScreen.screens.map(\.frame)) else { return }
        let left = line.left, display = line.display, width = line.to - line.from
        let offset = left ? -tip.x : tip.x
        let y = max(display.minY, line.y - tip.y)
        func active() -> Bool {
            !interrupted && !stopped && generation == errand && revision == model.bodyRevision &&
            !model.reduceMotion() && writing.frame() == frame && model.heldTool?.fits(model) == true
        }
        model.heldTool = HeldTool(.pencil, model: model)
        defer { putAway() }
        await walk(to: CGPoint(x: line.from - offset, y: y), errand: errand)
        guard active(), var tool = model.heldTool else { return }
        tool.left = left; tool.display = display; tool.pose = film.frames[0]; tool.tip = tip
        model.heldTool = tool; model.errandMood = .penning
        var gait = DrawingSteps()
        var contact: ContactCheck? = UsageLog.enabled ? ContactCheck() : nil
        defer { if let report = contact?.report(.writing) { model.record(report) } }
        var progress = 0.0, last = ProcessInfo.processInfo.systemUptime
        while active() {
            let now = ProcessInfo.processInfo.systemUptime
            progress = min(1, progress + min(0.05, now - last) / max(0.5, writing.seconds))
            last = now
            let before = anchor()
            move(CGPoint(x: line.from + progress * width - offset, y: y))
            guard active() else { return }
            gait.follow(model, grip: film, from: before, to: anchor(), mirrored: left, erasing: false)
            let reached = anchor().x + offset
            contact?.sample(CGPoint(x: reached, y: anchor().y + tip.y),
                            CGPoint(x: line.from + width * progress, y: y + tip.y))
            // Past the screen's edge the pencil can't be seen: that part is there once it gets to the edge.
            if abs(reached - line.to) < 0.01 { writing.reveal(frame.maxX); break }
            writing.reveal(reached)
            progress = max(0, min(1, (reached - line.from) / width))
            try? await Task.sleep(for: .milliseconds(33))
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
        guard !interrupted, !stopped, generation == errand else { return }
        let revision = model.bodyRevision
        // Turning mid-carry teleports the note to the opposite hand.
        let direction = target.x == start.x ? model.walkDir : (target.x < start.x ? -1 : 1)
        if carrying == nil { model.walkDir = direction }
        carrying?(start, model.walkDir)
        guard distance > 4 else { move(target); carrying?(target, model.walkDir); return }
        model.travelDir = direction
        model.observedRunDirection = nil
        defer {
            if let facing = model.observedRunDirection,
               let report = ContactCheck.run(dx: anchor().x - start.x, facing: facing) { model.record(report) }
            model.travelDir = nil
        }
        model.errandMood = .running; model.errandScene = nil
        let duration = Self.walkTime(distance, pace: pace), began = Date()
        while !interrupted && !stopped {
            let t = min(1, Date().timeIntervalSince(began) / duration)
            let eased = t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
            if errand != generation || revision != model.bodyRevision || model.heldTool?.fits(model) == false || (joinable && model.reduceMotion()) { break }          // a newer act: it turns there from where it is (or where that act put it)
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
    // The part of a sticker's screen (the one that shows most of it) clear of the Dock and the menu bar.
    static func usable(for note: NSRect) -> NSRect? {
        let on = most(of: note, among: NSScreen.screens.map(\.frame))
        return NSScreen.screens.first { $0.frame == on }?.visibleFrame
    }
    // Beside a sticker, on the screen it is on.
    static func beside(_ note: NSRect) -> NSPoint {
        beside(note, on: usable(for: note) ?? NSScreen.main?.visibleFrame ?? note)
    }
}
