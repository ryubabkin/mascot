import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // MARK: Performances and the repertoire
    var performancesOn: Bool { preference("performances", true) && engine == "cloud" }
    var mayPerform: Bool {
        performancesOn && online && approvals.isEmpty && questions.isEmpty && !failed && hiding == nil && chase == nil && leftAt == nil
    }
    // The borders that stop a movement, whoever chose it: "Reduce motion", a call, focus or held alerts. When and
    // whether to move is the conversation's choice (its stage line); these only stop it.
    var mayMove: Bool { movesForUser && !inCallNow && !holdingAlerts }
    // In a reply to the user's own request a call is no border: they are talking to it, and asked (otherwise
    // "jump on one leg" during a call showed nothing). What it does by itself still keeps still in a call.
    var movesForUser: Bool { mayPerform && !reduceMotion() && !focusing && !buddyHidden }
    // A new scene, written for this reply (scene="new").
    // aside: drawn to keep, not to play now (a look's new scene while another plays): what plays now is left alone.
    func askPerformer(_ movement: String, asked: Bool, unasked: Bool = false, waits: Bool = false, retire: String? = nil, aside: Bool = false, from: String = "", now: Date = Date()) {
        if aside { performId += 1; setAside[performId] = asked }
        else {
            if let old = awaiting { setAside[old.id] = old.asked }      // still kept when it comes
            performId += 1; awaiting = (performId, asked, now); performAsked = now; awaitingWanted = movement
        }
        if let retire { sceneRetire[performId] = retire }
        if unasked { drawingUnasked.insert(performId) } else if asked { drawingAsked[performId] = (movement, now, nil) }
        if waits { drawingWaited.insert(performId) }
        let given: [String: Any] = [:], worn = outfit.things
        var request: [String: Any] = ["type": "write_scene", "id": performId, "unasked": unasked, "character": CharacterPack.chosen.id, "wanted": movement, "lessons": book.lessons, "examples": unasked && !aside ? book.examples : book.examples(for: movement), "given": given, "worn": worn]
        if asked, !unasked, !from.isEmpty, let source = book.named(from)?.script, source.utf16.count <= 6000 {
            drawingAsked[performId]?.source = from
            request["source"] = source
            request["examples"] = book.examples(for: movement, excluding: source)
        }
        send(request)
    }
    // The reply's stage direction (assistant/prompts/BODY.md): the scene its body plays, its face, whether the conversation
    // is over, or that the words were not meant for it. The words never wait for a scene that has to be written.
    func take(stage m: [String: Any], now: Date = Date()) {
        guard busy else { return }
        // The judge's first face: shown at once, replaced by the reply's own stage line, an empty face too.
        if m["early"] as? Bool == true { let before = expression?.until; show(face: m["face"] as? String ?? "", now: now); earlyFace = expression?.until != before ? expression?.face : nil; return }
        dropEarlyFace()
        // The user's own request, not an event of its own nor words overheard (from the call itself, say).
        let byUser = eventTurn != turn && !overheardTurn
        record(["event": "stage", "scene": logName(m["scene"] as? String ?? ""), "face": logFace(m["face"] as? String ?? ""), "kind": m["silent"] as? Bool == true ? "not for it" : m["end"] as? Bool == true ? "ends" : "",
                "why": (m["scene"] as? String ?? "").isEmpty || (byUser && movesForUser) ? "" : whyStill ?? ""])
        // Not for it: nothing is shown or said, and attending ends when it would have before these words.
        if m["silent"] as? Bool == true { silentReply = true; activity = ""; text = ""; speaker.stop(); awakeUntil = min(awakeUntil, untilBeforeHeard); return }
        if let alternative = m["nonverbal"] as? String, !alternative.isEmpty {
            guard !silentTurn, eventTurn != turn else { return }
            activity = ""
            endsConversation = m["end"] as? Bool == true
            let scene = (m["scene"] as? String ?? "").lowercased()
            let face = Expression(m["face"] as? String ?? "")
            // An answer has to show immediately. Do not commission art, change
            // clothes or start an asynchronous sketchbook review for it.
            guard (byUser ? movesForUser : mayMove && mayGoUnasked(moving: true, now: now)),
                  errandMood == nil, !dragging, !listening, !transcribing,
                  scene.isEmpty ? face != nil : playable.contains(where: { $0.name.lowercased() == scene }) else {
                text = String(alternative.prefix(80))
                return
            }
            if scene.isEmpty {
                // Keep the expression visible when the microphone returns to passive listening.
                askedMood = (.idle, "idle", now, now.addingTimeInterval(Expression.unsaid))
            } else {
                _ = act(scene, what: "", unasked: !byUser, now: now)
            }
            expression = face.map { ($0, now.addingTimeInterval(Expression.unsaid)) }
            cuedGesture = face == nil ? nil : now
            nonverbal = (now, expression?.until)
            stagedTurn = turn
            return
        }
        if byUser, !silentTurn, let quote = m["wearrequest"] as? String,
           !quote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, lastRequest.contains(quote) {
            changeWear(m, requested: true, now: now)
        }
        if m["end"] as? Bool == true { endsConversation = true }
        if let keep = m["keep"] as? Bool { keepMarked = keep }
        show(face: m["face"] as? String ?? "", now: now)
        let scene = (m["scene"] as? String ?? "").lowercased(), before = (performId, filmId)
        // Only the ids this reply's scene took: a film of something unasked still on its way keeps its own borders.
        let mine = { byUser ? (self.performId != before.0 ? self.performId : -1, self.filmId != before.1 ? self.filmId : -1) : nil }
        // A scene the user gave to goodbyes (repertoire_change) plays at the end when the reply named none.
        if scene.isEmpty, m["end"] as? Bool == true, byUser ? movesForUser : mayMove { actOut("goodbye", now: now); stagedTurn = turn; forUser = mine(); return }
        guard !scene.isEmpty, byUser ? movesForUser : mayMove else { return }
        // In a turn of its own (an event, a wake-up) a scene is something done unasked: it passes the gate, and counts.
        if !byUser, !mayGoUnasked(moving: true, now: now) { return }
        // Celebrating is the reply's own choice; a scene the user gave to celebrations plays in its place.
        if scene == "celebrating", actOut("celebration", now: now) { stagedTurn = turn; forUser = mine(); return }
        if act(scene, what: m["what"] as? String ?? "", unasked: !byUser, waits: byUser && m["wait"] as? Bool == true, from: byUser ? m["from"] as? String ?? "" : "", now: now) {
            stagedTurn = turn; forUser = mine()
            // A short built-in gesture needs no second film or writer. Leave the
            // awaited id intact so the reviewed scene can take over immediately.
            if byUser, scene == "new", !silentTurn, !dragging, !listening, !transcribing,
               errandMood == nil, performance == nil, askedMood == nil,
               let during = m["during"] as? String,
               let own = playable.first(where: { $0.name.lowercased() == during }) {
                perform(Performance(name: own.name, about: own.about, mood: own.mood, seconds: own.seconds), now: now, counts: false)
            }
        }
    }
    func receiveCue(face: String, scene: String) {
        guard busy, !silentReply, !silentTurn else { return }
        let request = turn, byUser = eventTurn != turn && !overheardTurn
        // Start preparing the variant while the voice is still synthesising its phrase.
        let gesture = playable.first { $0.name.lowercased() == scene }
        if partsSpoken, movesForUser, let mood = gesture?.mood ?? (scene.isEmpty ? Mood.talking : nil) {
            let name = gesture?.name ?? mood.rawValue
            _ = film(for: mood, at: Date(), preparing: (name, Expression(face)))
        }
        let action = { [weak self] in
            guard let self, self.turn == request, !self.listening, !self.transcribing,
                  !self.ears.capturing, self.errandMood == nil, !self.failed else { return }
            let now = Date()
            guard byUser ? self.movesForUser : self.mayMove && self.mayGoUnasked(moving: true, now: now) else { return }
            self.speaker.phase("cue")
            self.show(face: face, now: now)
            guard !scene.isEmpty, scene != "new" else { return }
            let before = self.filmId
            if self.act(scene, what: "", unasked: !byUser, now: now) {
                if gesture != nil, Expression(face) != nil { self.cuedGesture = self.askedMood?.began }
                self.stagedTurn = request
                if byUser && self.filmId != before { self.forUser = (-1, self.filmId) }
            }
        }
        if let last = partsWaiting.last {
            partCues[partsWaiting.count - 1, default: []].append((last.count, action))
        } else if partsSpoken {
            speaker.cueNextPhrase(action)
        } else {
            action()
        }
    }

    // A tool's act later in the same reply (a sticker, a drawing, a move) takes over from the scene that reply's stage
    // line began: the reply chose both, the act last ("working" kept both stickers from
    // being acted out). So that scene doesn't keep it where it is (Errands.whyStays), and goes once an errand sets off,
    // with a kept scene's film still on its way. A scene from anywhere else (a look, an earlier request) still holds it.
    var stagedNow: Bool { busy && stagedTurn == turn }
    // A change it goes to (change: true) takes over any scene, also one from an earlier request.
    func actTakesOver(change: Bool = false) {
        guard stagedNow || change else { return }
        dropPerformance(); sceneWaiting = sceneWaiting.filter { !$0.value.asked }
    }
    // A scene by name, played once: one of its own, a kept one, or a new one to be drawn from "what".
    // Whether anything began: "new" needs what to draw, and a name it has.
    // unasked: drawn by its own choice (a look, a turn of its own), paid from the day's allowance (bridge/allowance.mjs).
    // waits: the user asked to see it (wait="yes"); one the reply chose by itself doesn't keep them waiting.
    @discardableResult func act(_ scene: String, what: String, unasked: Bool = false, waits: Bool = false, retire: String? = nil, from: String = "", now: Date) -> Bool {
        if scene == "new" {
            guard !what.isEmpty else { return false }
            askPerformer(what, asked: true, unasked: unasked, waits: waits, retire: retire, from: from, now: now)
        } else if let own = playable.first(where: { $0.name.lowercased() == scene }) {
            record(["event": "performance", "kind": "built in"]); perform(Performance(name: own.name, about: own.about, mood: own.mood, seconds: own.seconds), now: now)
        } else if let sketch = book.named(scene) {
            record(["event": "performance", "kind": "kept"]); play(sketch, asked: true, now: now)
        } else { return false }
        return true
    }
    // The chosen character's sketchbook.
    var book: Sketchbook { sketchbook.open(CharacterPack.chosen.id); return sketchbook }
    // What the scene writer answered: a new scene with its film, or nothing.
    func sceneArrived(id: Int, _ m: [String: Any], now: Date = Date()) {
        if reflection?.id == id {
            syncBoredom()
            expireReflection(now: now)
            guard reflection?.id == id else { return }
        }
        // One no longer to be played (another request came, a game began): it still goes into the sketchbook.
        let retire = sceneRetire.removeValue(forKey: id), byItself = drawingUnasked.remove(id) != nil
        // One the conversation asked for: it hears what became of it, whatever came between, so it can say so or try again.
        let told = drawingAsked.removeValue(forKey: id), waited = drawingWaited.remove(id) != nil
        func tell(_ what: String) { if let told { madeTold("the new scene \"\(told.what)\" asked at \(Self.hourMinute.string(from: told.at)) \(what)", now: now) } }
        func failed() -> String {
            let why = Self.plainWhy(m["why"] as? String ?? "")
            return "was not drawn" + (m["interrupted"] as? Bool == true ? ": a newer request stopped it" : m["blocked"] as? Bool == true ? ": the critic stopped it" : "") + (why.isEmpty ? "" : " (\(why))")
        }
        if let timing = m["timing"] as? [String: Any] {
            var metrics: [String: Any] = ["event": "performance", "kind": "timing"]
            for key in ["queue_ms", "write_ms", "render_ms", "review_ms", "repair_ms", "repairs", "review_pass", "review_reject", "review_unseen", "writer_init_ms", "writer_reused", "writer_cached", "writer_output"] {
                if let value = timing[key] as? Int, value >= 0 { metrics[key] = value }
            }
            if metrics.count > 2 { record(metrics) }
        }
        // What one costs, for its looks: the last drawn, writer and critic together.
        if m["script"] != nil, let tokens = m["tokens"] as? Int { UserDefaults.standard.set(tokens + (m["criticTokens"] as? Int ?? 0), forKey: "sceneTokens") }
        if let asked = setAside.removeValue(forKey: id) {
            let refused = m["blocked"] as? Bool == true || m["spent"] as? Bool == true || m["interrupted"] as? Bool == true
            // The book may have filled or the named slot become protected while the critic worked.
            let room = reflection?.id != id || !book.full || (retire.flatMap(book.named)?.uses.isEmpty == true)
            let keptAs = asked && room && !refused ? keep(m, retire: retire, reflected: reflection?.id == id, preserving: told?.source) : nil, kept = keptAs != nil
            if reflection?.id == id {
                reflection = nil
                if kept { boredom.lastDrawn = now; boredom.drawingResult = .kept }
                else if m["blocked"] as? Bool == true { boredom.drawingResult = .blocked }
                else if m["spent"] as? Bool == true { boredom.drawingResult = .spent }
                else if m["interrupted"] as? Bool == true { boredom.drawingResult = .interrupted }
                else { boredom.drawingResult = .failed }
                if let result = boredom.drawingResult { record(["event": "reflection", "kind": result.rawValue]) }
                saveBoredom(now: now, at: true)
            }
            if kept, byItself { scenesDrawn(now: now) }
            if m["spent"] as? Bool != true { tell(keptAs.map { "is drawn and kept as \"\($0.name)\", not shown as something newer came first; name it to show it" } ?? failed()) }
            // One its look began while another scene played: its looks hear what became of it, as the conversation would.
            if told == nil, byItself {
                lookTold(m["spent"] as? Bool == true ? "could not draw the new scene it began: the day's tokens for now were spent"
                         : keptAs.map { "drew the new scene it began, kept as \"\($0.name)\"" } ?? "could not draw the new scene it began: it " + failed(), now: now)
            }
            record(["event": "performance", "kind": kept ? "kept for later" : m["spent"] as? Bool == true ? "allowance spent" : "set aside", "tokens": (m["tokens"] as? Int ?? 0) + (m["criticTokens"] as? Int ?? 0), "why": kept ? "" : Self.plainWhy(m["why"] as? String ?? "")])
            return
        }
        guard let wanted = awaiting, wanted.id == id else { return }
        awaiting = nil
        // Not drawn because the day's allowance for now was spent (bridge/allowance.mjs): the conversation hears so.
        if m["spent"] as? Bool == true { lookTold("could not draw the new scene \"\(awaitingWanted)\": the day's tokens for now were spent", now: now); record(["event": "performance", "kind": "allowance spent"]); return }
        // How long the scene took and what writing it spent; how long the critic took and what it spent.
        if let performAsked { record(["event": "performance", "ms": Int(now.timeIntervalSince(performAsked) * 1000), "tokens": m["tokens"] as? Int ?? 0]) }
        if let looked = m["looked"] as? Int { record(["event": "performance", "kind": "checked", "ms": looked, "tokens": m["criticTokens"] as? Int ?? 0]) }
        // A new scene goes into the sketchbook whatever happens next, so it is there another time.
        let new = wanted.asked ? keep(m, retire: retire, preserving: told?.source) : nil
        if new != nil, byItself { scenesDrawn(now: now) }      // counted once it is there: one not drawn cost little or nothing
        // Not drawn: nothing more to do than say so, with the writer's or critic's reason in the log too.
        if new == nil {
            tell(failed())
            record(["event": "performance", "kind": m["blocked"] as? Bool == true ? "blocked" : "none", "why": Self.plainWhy(m["why"] as? String ?? "")]); return
        }
        // One the reply chose by itself, come after its answer was over: kept among its scenes for another time, not played
        // out of the blue (only a scene they asked for is waited for).
        if let new, !waited, !byItself, !busy, !speaking, partsWaiting.isEmpty {
            tell("is drawn and kept as \"\(new.name)\", not shown as your answer was over by then; name it to show it")
            record(["event": "performance", "kind": "kept for later"]); return
        }
        // However long it took, one still waited for is played: a newer request or a game would have set it aside.
        let byUser = forUser?.perform == id
        guard byUser ? movesForUser : mayMove else {
            if let new { tell("is drawn and kept as \"\(new.name)\", not shown as it was no moment to move; name it to show it") }
            record(["event": "performance", "kind": "not now"]); return
        }
        guard !listening, !ears.capturing, !transcribing else {
            record(["event": "performance", "kind": "listening"])
            if let new { sceneLater = (new, now.addingTimeInterval(Stage.waitsFor), byUser) }      // it was asked for: shown as soon as it stops listening
            return
        }
        if let new {
            record(["event": "performance", "kind": "written"]); book.played(new.name); perform(new, now: now)
            if byItself { actedOut("played your new scene \"\(new.name)\"", now: now) }      // what the user does after it is kept, as for a remark
            return
        }
        record(["event": "performance", "kind": "none"])
    }
    // The writer's reason, as a line for the conversation: one line, no quotes, no home folder, 200 characters at most.
    static func plainWhy(_ s: String) -> String {
        var t = s.replacingOccurrences(of: NSHomeDirectory(), with: "~").replacingOccurrences(of: #"[\s"“”«»]+"#, with: " ", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespaces)
        return String(t.prefix(200))
    }

    // A scene from the sketchbook: its film is made again, with what it wears now, and it plays when that comes.
    @discardableResult func play(_ sketch: Sketch, asked: Bool, now: Date) -> Int {
        filmId += 1; sceneWaiting[filmId] = (sketch, now, asked, CharacterPack.chosen.id, outfit.things)
        let given: [String: Any] = [:], worn = outfit.things
        send(["type": "scene_film", "id": filmId, "character": CharacterPack.chosen.id, "script": sketch.script, "given": given, "worn": worn, "unasked": !asked])
        return filmId
    }
    // The frame of a written scene that is showing on the stage now.
    func sceneNow(at now: Date) -> [Film.Shape]? {
        guard let scene = performance?.scene else { return nil }
        let age = now.timeIntervalSince(performedSince)
        return age >= 0 && age < scene.film.seconds ? scene.film.frame(at: age) : nil
    }
    // After a verdict, the mascot writes its lessons again from all of them. Not waited for.
    func askLessons() {
        let feedback = book.judged
        guard !feedback.isEmpty else { return }
        filmId += 1
        send(["type": "lessons", "id": filmId, "character": book.character, "judged": feedback, "comparison": book.comparison ?? "", "lessons": book.lessons])
    }
    // "counts": something it chose. "reactable": a stroke or shake right after it is told to the session as being about it.
    func perform(_ what: Performance, now: Date = Date(), counts: Bool = true, reactable: Bool? = nil) {
        guard what.scene != nil || what.mood != nil else { return }
        if what.scene != nil { syncBoredom() }
        sceneLearning.played(what.scene == nil || !(reactable ?? counts) ? nil : book.named(what.name), now: now)
        if what.scene != nil && (reactable ?? counts) && !requestPrivate && !privateTalk && !overheardNext {
            let owner = book.character
            recentScenes.removeAll { $0.character != owner || $0.name == what.name }
            recentScenes.insert((what.name, owner, now), at: 0)
            recentScenes = Array(recentScenes.prefix(2))
        }
        if reactable ?? counts { lastPerformance = (what, now.addingTimeInterval(what.duration)) }
        if let mood = what.mood { askedMood = (mood, what.name, now, now.addingTimeInterval(what.duration)); performance = nil }
        else { askedMood = nil; performance = what; performedSince = now }
        pausePastime(now: now)
    }
    // Whether the chosen character can show this mood: one made as scripts has the scenes it was given, the others have all.
    func shows(_ mood: Mood) -> Bool { mood == .pastime ? pastimeNow != nil : CharacterPack.chosen.scripted.map { $0.contains(mood.rawValue) } ?? true }
    // Which pastime is on, when the mood is .pastime: one it was asked for, or the one it picked by itself.
    var pastimeNow: String? { askedMood.flatMap { $0.mood == .pastime ? $0.name : nil } ?? pastime?.name }
    // The pastime it was asked for, while that still plays: once it has, the one it picked by itself is drawn, from its own start.
    func askedPastime(at now: Date) -> String? { askedMood.flatMap { $0.mood == .pastime && now < $0.until ? $0.name : nil } }
    // What it can show by name without anything new being written: every scene the character has, each with what it
    // shows (the scene's own words) and, for one the app also calls by name, when the app shows it. Nothing here
    // chooses: the conversation reads the list (its stage line, `repertoire_list`) and names what fits.
    var playable: [(name: String, mood: Mood, about: String, when: [String], uses: String, seconds: Double?)] {
        CharacterPack.chosen.said.values.sorted { $0.name < $1.name }.compactMap { s in
            if let m = Mood(rawValue: s.name) { return m == .performing || m == .pastime ? nil : (s.name, m, s.about, s.when, s.moment, nil) }
            return s.seconds > 0 ? (s.name, Mood.pastime, s.about, s.when, Repertoire.pastimeUse, s.seconds) : nil
        }
    }
    // What the mascot's own window shows for this mood right now, from the mood's script: with what it wears and
    // the reply's expression. "dir": which way it is running, where a game moves it. While a film is on its way
    // it stands as in idle, or shows whatever of it there is, or nothing yet.
    func filmShapes(for mood: Mood, at now: Date, dir: Int = 0) -> [Film.Shape] {
        if mood == .penning, let tracingPose { return tracingPose }
        if let found = film(for: mood, at: now, dir: dir) {
            let frame = found.film.frame(at: found.position, round: found.round)
            if mood == .running, let heldTool, heldTool.pose == nil {
                return frame + heldTool.kind.carried(left: heldTool.left)
            }
            return frame
        }
        guard mood != .performing else { return [] }
        if mood != .idle, let idle = film(for: .idle, at: now) { return idle.film.frame(at: idle.position, round: true) }
        return []
    }
    func pencilSteps() -> Film? { film(for: .penning, at: Date(), stride: true)?.film }
    func pencilFilm() -> Film? { film(for: .penning, at: Date())?.film }

    // How long the scene for this mood lasts, from its film or, before that comes, from what its script says; nil
    // when the character doesn't have it or its length isn't known.
    func sceneSeconds(_ mood: Mood, at now: Date = Date()) -> Double? {
        guard shows(mood), mood != .performing, mood != .pastime else { return nil }
        if let film = film(for: mood, at: now)?.film { return film.seconds }
        return CharacterPack.chosen.said[mood.rawValue].flatMap { $0.seconds > 0 ? $0.seconds : nil }
    }
    // How long until that picture changes; nil when there is no film for it.
    func filmWait(for mood: Mood, at now: Date) -> Double? {
        film(for: mood, at: now).map { $0.film.wait(from: $0.position, round: $0.round) }
    }
    private func film(for mood: Mood, at now: Date, dir: Int = 0, stride: Bool = false, preparing: (name: String, face: Expression?)? = nil) -> (film: Film, position: Double, round: Bool)? {
        guard mood != .performing else { return nil }
        let pack = CharacterPack.chosen
        var mood = mood
        if !shows(mood) { guard mood != .idle else { return nil }; mood = .idle }      // a scene it wasn't given: it stands by
        // What it wears, in every scene: a scene that uses a spot itself (its own cap, shut eyes, a hand holding a cup)
        // leaves off what goes there (player-run.mjs).
        var given: [String: Any] = [:], worn = outfit.things
        // Running goes some way: a game gives it, a walk keeps its own (none, and the scene had no way to look).
        if mood == .running {
            let facing = dir != 0 ? dir : (travelDir ?? walkDir)
            given["dir"] = facing
            if travelDir != nil { observedRunDirection = facing }
        }
        if stride { given["stride"] = 1 }
        // A pastime is the scene of its own name; every other mood is the scene named as the mood.
        let asked = askedPastime(at: now)
        let scene = preparing?.name ?? (mood == .pastime ? asked ?? pastime?.name ?? "idle" : mood.rawValue)
        let combined = cuedGesture != nil && askedMood?.began == cuedGesture && askedMood?.mood == mood
        let expressionToDraw = preparing == nil ? expression(at: now) : preparing?.face
        if let face = expressionToDraw, mood != .running, !stride, preparing != nil || combined || Expression.shows(in: mood) {
            if let eyes = face.eyes { given["eyes"] = eyes.rawValue }
            if let mouth = face.mouth { given["mouth"] = mouth.rawValue }
            if let sign = face.sign { given["sign"] = "\(sign)"; worn.append("sign") }
        }
        if preparing == nil, given["eyes"] == nil, eyesFree(mood, scene: scene), let look = eyesToPointer() { given["gaze"] = look }
        if pack.scripted != nil { worn = worn.filter(pack.wornScripts.contains) }
        let key = (["\(pack.id)/\(scene)"] + given.keys.sorted().map { "\($0)=\(given[$0]!)" } + worn).joined(separator: " ")
        // An exact source match can use the validated frames already on disk.
        if !filmFresh.contains(key) { askFilm(key, scene: scene, given: given, worn: worn, now: now) }
        if preparing != nil { return nil }
        if films[key] != nil, filmOrder.last != key {
            filmOrder.removeAll { $0 == key }
            filmOrder.append(key)
        }
        // A generic cached running film can face the wrong way. A writing film
        // would move the pencil and draw its own lines during a desktop stroke.
        if stride || mood == .running {
            guard let exact = films[key] else { return nil }
            return (exact, now.timeIntervalSinceReferenceDate, true)
        }
        // A cached fallback must not bring back clothing that has come off.
        let base = "\(pack.id)/\(scene)"
        let previous = films[key] == nil && !worn.isEmpty ? filmOrder.last { candidate in
            candidate.hasPrefix(base + " ") && candidate.dropFirst(base.count + 1).split(separator: " ").allSatisfy { worn.contains(String($0)) }
        } : nil
        let dressing = previous.flatMap { films[$0] }
        if films[key] == nil, dressing == nil, films[base] == nil, !filmLooked.contains(base) {
            if Self.underTest { filmLooked.insert(base); if let old = filmCache.read(base) { remember(old, as:base) } }
            else if base != key { askFilm(base, scene:scene, given:[:], worn:[], now:now) }
        }
        guard let film = films[key] ?? dressing ?? films[base] else { return nil }
        // A mood whose beginning the app keeps plays from that moment; the others go round with the clock.
        let timed = askedMood.map { $0.mood == mood && now < $0.until } ?? false || errandScene?.mood == mood || mood == .pastime || [.yawning, .appearing, .leaving, .hiding].contains(mood)
        if mood == .pastime, asked == nil { return (film, pastimePosition(film, at: now), false) }   // its own: entry, body going round, exit
        return timed ? (film, age(of: mood, at: now), false) : (film, now.timeIntervalSinceReferenceDate, true)
    }
    // Asked for once; if no film comes, again after a while.
    func askFilm(_ key: String, scene: String, given: [String: Any], worn: [String], now: Date) {
        if let asked = filmFailed[key], now.timeIntervalSince(asked) < Film.retry { return }
        if testSend == nil { guard !Self.underTest else { return }; _ = try? connect() }
        filmId += 1; filmAsked[filmId] = key; filmFailed[key] = now
        let id = filmId, actor = CharacterPack.chosen.id
        let lookup = films[key] == nil && filmLooked.insert(key).inserted
        func request(_ cached: Film?, _ stamp: String?) {
            guard filmAsked[id] == key else { return }
            if let cached, films[key] == nil {
                remember(cached,as:key); filmStamps[key] = stamp
                objectWillChange.send()
            }
            var message: [String:Any] = ["type":"film", "id":id, "character":actor, "scene":scene, "given":given, "worn":worn]
            if let stamp = filmStamps[key], films[key] != nil { message["source"] = stamp }
            send(message)
        }
        let cache = filmCache
        if !lookup || cache.folder == nil { request(nil,nil) }
        else if Self.underTest { request(cache.read(key),nil) }
        else {
            FilmCache.fetch.async {
                let hit = cache.cached(key)
                let old = hit?.0 ?? cache.read(key)
                DispatchQueue.main.async { request(old,hit?.1) }
            }
        }
    }
    func filmArrived(id: Int, ok: Bool, film raw: Any?, packet: Data? = nil, unchanged: Bool = false) {
        if let waiting = sceneWaiting.removeValue(forKey: id) {       // a kept scene's film: it plays now, if it is still wanted
            let now = Date()
            guard waiting.character == CharacterPack.chosen.id, waiting.worn == outfit.things else { return }
            // One that cannot be drawn leaves the drift, as a name it no longer has does, and is not asked for again and again.
            guard ok, let film = raw as? Film ?? Film(raw) else {
                if forUser?.film == id { madeTold("could not render " + waiting.sketch.name, now: now) }
                if !waiting.asked { drift?.removeAll { $0 == waiting.sketch.name }; record(["event": "drift", "kind": "skips", "why": "a kept scene it cannot draw"]) }
                return
            }
            let explicit = forUser?.film == id
            let replay = Performance(name: waiting.sketch.name, about: waiting.sketch.about, when: waiting.sketch.when,
                                     scene: .init(script: waiting.sketch.script, film: film))
            if explicit && (listening || ears.capturing || transcribing) {
                sceneLater = (replay, now.addingTimeInterval(Stage.waitsFor), true)
                return
            }
            guard explicit || now.timeIntervalSince(waiting.at) <= Stage.filmLate, explicit ? movesForUser : mayMove,
                  !listening, !ears.capturing, !transcribing else {
                if explicit { madeTold("could not replay " + replay.name + " while movement was unavailable", now: now) }
                if !waiting.asked { record(["event": "drift", "kind": "skips", "why": now.timeIntervalSince(waiting.at) > Stage.filmLate ? "a kept scene's film too late" : "busy when its film came"]) }
                return
            }
            book.played(waiting.sketch.name)
            perform(replay, now: now, counts: waiting.asked, reactable: true)
            return
        }
        guard let key = filmAsked.removeValue(forKey: id) else { return }
        if ok && unchanged {
            filmFailed[key] = nil
            if films[key] != nil { filmFresh.insert(key) }
            return
        }
        guard ok, let new = raw as? Film ?? Film(raw) else { record(["event": "film", "kind": ok ? "refused" : "failed"]); return }
        filmFailed[key] = nil; filmFresh.insert(key); remember(new, as: key)
        filmStamps[key] = nil
        if let packet { filmCache.persist(packet, forKey:key) }
        else if Self.underTest { filmCache.write(key, raw) }
    }
    // Its eyes turn towards the pointer, as one of the eyes every character's scenes
    // already have (left, right, up, down), so each way is a film drawn once and nothing runs live. Nil when the pointer
    // is close by (it looks out at the user), off in Settings, or it isn't on screen.
    // Where its eyes are free to follow: standing idle (also as the pastime it chose), or a scene that says so (looksAround: sitting, exercising, coffee between sips).
    // Never while it is busy with something, and in a frame where the scene sets its eyes itself (a sip of coffee), those stay (player-run.mjs).
    func eyesFree(_ mood: Mood, scene: String) -> Bool {
        if mood == .idle { return true }
        guard mood == .pastime else { return false }
        if scene == "idle" { return true }
        let base = "\(CharacterPack.chosen.id)/\(scene)"
        return (films[base] ?? films.first { $0.key.hasPrefix(base + " ") }?.value)?.looksAround ?? false
    }
    // The way its eyes look now, in this mood: nil where they don't follow.
    func gaze(in mood: Mood, at now: Date) -> String? {
        guard mood == .idle || mood == .pastime else { return nil }
        let scene = mood == .pastime ? askedPastime(at: now) ?? pastime?.name ?? "idle" : "idle"
        return eyesFree(mood, scene: scene) ? eyesToPointer() : nil
    }
    func eyesToPointer() -> String? {
        guard preference("eyesFollow", true), let me = creatureFrame(), let p = pointerAt() else { return nil }
        let dx = p.x - me.midX, dy = p.y - me.midY
        guard max(abs(dx), abs(dy)) > max(me.width, me.height) * 0.75 else { return nil }
        return abs(dx) >= abs(dy) ? (dx < 0 ? "left" : "right") : (dy < 0 ? "up" : "down")
    }
    // Every frame of the character's plain idle film (nothing worn, no face given): where its body goes as it breathes.
    func plainIdle() -> [Film.Shape] {
        let base = "\(CharacterPack.chosen.id)/idle"
        return (films[base] ?? filmCache.cached(base)?.0 ?? filmCache.read(base))?.frames.flatMap { $0 } ?? []
    }
    func remember(_ film: Film, as key: String) {
        films[key] = film; filmOrder.removeAll { $0 == key }; filmOrder.append(key)
        filmCosts[key] = film.memoryCost
        trimFilms(count: Film.kept, bytes: 96 * 1024 * 1024)
    }
    func trimFilms(count: Int, bytes: Int) {
        var cost = filmOrder.reduce(0) { $0 + (filmCosts[$1] ?? 0) }
        while filmOrder.count > 1 && (filmOrder.count > count || cost > bytes) {
            let evicted = filmOrder.removeFirst()
            films[evicted] = nil
            cost -= filmCosts.removeValue(forKey:evicted) ?? 0
            filmStamps[evicted] = nil
            filmFresh.remove(evicted)
            filmLooked.remove(evicted)
        }
    }
    // Marks to draw on a display: the creature goes there and plays the scene its tool named (the window does it), and
    // they begin once it is there, never from the air; where it can't go, at once. What it
    // does is told back. "wiping": marks already there that it wipes off once there, as the new ones begin (clear: true).
    @discardableResult func drawOnScreen(_ marks: [Mark], on display: NSRect, act: (scene: String, seconds: Double?), wiping: Set<Int> = []) -> String {
        let before = whiteboard.marks.count
        let declined = whiteboard.add(marks, on: display, front: Self.underTest ? nil : NSWorkspace.shared.frontmostApplication?.bundleIdentifier, replacing: wiping)
        let room = declined > 0 ? "Could not add \(declined) marks. Erase marks to make room (limit \(Mark.kept)). " : ""
        let new = Array(before..<whiteboard.marks.count)
        if new.isEmpty { return room }
        let ids = new.map { whiteboard.marks[$0].id }
        let begin = { [weak self] in guard let self else { return }; self.whiteboard.wipe(wiping); for id in ids { self.whiteboard.begin(id: id) } }
        guard let drawMarks else { begin(); return room }
        return room + drawMarks(new, wiping, act.scene, act.seconds, begin)
    }
    // Target actual ink, even when the centre of several marks is blank.
    func wipeScreen(act: (scene: String, seconds: Double?)) -> String? {
        let there = whiteboard.showing
        guard let target = there.first(where: { $0.since != nil }) ?? there.first else { return "There was no drawing on the screen." }
        guard let first = whiteboard.live(target.id) else { return nil }
        let ids = Set(there.map(\.id)), revision = whiteboard.geometryRevision
        let feet = Whiteboard.standing(at: first.mark.start, on: first.display)
        return wipeMarks?(feet, act.scene, act.seconds) { [weak self] in
            guard let board = self?.whiteboard, board.geometryRevision == revision,
                  board.live(first.id)?.display == first.display else { return }
            board.wipe(ids)
        }
    }
    // The act a tool named: its scene, the tool's own unless the assistant named another (the helper fills
    // it in), and for how long. Going there is not the assistant's to choose (what it changes
    // it touches; a sticker can't appear from nowhere, a drawing from the air): "none" only means no scene of its own
    // there, so it walks there, carries and writes, and plays nothing more.
    func actOf(_ args: [String: Any]) -> (scene: String, seconds: Double?) {
        let scene = (args["scene"] as? String ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        guard scene != "none" else { return ("none", 0) }
        let seconds = (args["seconds"] as? NSNumber)?.doubleValue
        return (String(scene.prefix(30)), seconds.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil })
    }
    func endNonverbal() {
        guard let reply = nonverbal else { return }
        if askedMood?.began == reply.began { askedMood = nil }
        if expression?.until == reply.faceUntil { expression = nil }
        if cuedGesture == reply.began { cuedGesture = nil }
        nonverbal = nil
    }
    // A dead helper cannot return these IDs. Leave already-playing films alone.
    func abandonSceneJobs() {
        awaiting = nil
        awaitingWanted = ""
        drawingAsked.removeAll()
        drawingWaited.removeAll()
        drawingUnasked.removeAll()
        sceneRetire.removeAll()
        setAside.removeAll()
        filmAsked.removeAll()
        if reflection != nil {
            reflection = nil
            boredom.drawingResult = .interrupted
            saveBoredom(now: Date(), at: true)
        }
    }
    func dropPerformance() {
        endNonverbal()
        if let a = awaiting { setAside[a.id] = a.asked }      // what is being written is kept when it comes, not played
        awaiting = nil; performance = nil; askedMood = nil
        sceneWaiting.removeAll(); sceneLater = nil
    }
    // A written scene into the sketchbook, as a performance to play.
    func keep(_ m: [String: Any], retire: String? = nil, reflected: Bool = false, preserving: String? = nil) -> Performance? {
        guard let script = m["script"] as? String, let film = Film(m["film"]),
              let sketch = book.add(name: film.name, about: film.about, when: film.when, occasions: film.occasions, script: script, retire: retire, reflected: reflected, preserving: preserving) else { return nil }
        return Performance(name: sketch.name, about: sketch.about, when: sketch.when, scene: .init(script: script, film: film))
    }
    // A rule for the scenes it makes up, said aloud ("no scenes with food"): added to the user's own style notes.
    func sceneRuleTool(_ args: [String: Any]) -> (Bool, String) {
        guard let rule = Plain.clean(args["rule"] as? String ?? "") else { return (false, "That is no rule: a few plain words are needed.") }
        let now = Setup.artStyle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard now.count + rule.count + 3 <= Setup.longestArtStyle else { return (false, "The style notes are full: the user can shorten them in Settings.") }
        Setup.artStyle = (now.isEmpty ? "" : now + "\n") + "- " + rule + "\n"
        objectWillChange.send()
        return (true, "Added to the style notes for your scenes: \(rule). It applies from the next new scene.")
    }
    // The conversation takes a scene it made out of its sketchbook (when the user doesn't like it), with what was wrong with it:
    // it is not shown again, and the scene writer's notes are written again from the scenes taken out.
    func removeSceneTool(_ args: [String: Any]) -> (Bool, String) {
        let name = (args["name"] as? String ?? "").lowercased(), why = (args["reason"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let sketch = book.named(name) else { return (false, "You have no scene you made called \"\(name)\". Yours: " + (book.kept.isEmpty ? "none." : book.kept.map(\.name).joined(separator: ", "))) }
        guard sketch.uses.isEmpty else { return (false, "That scene is used for: \(sketch.uses.joined(separator: ", ")). It stays until it is taken off that moment (repertoire_change).") }
        guard book.reject(name, reason: why) else { return (false, "It could not be removed.") }
        if performance?.name == name { performance = nil }
        sendPersona(); record(["event": "performance", "kind": "removed"]); askLessons()
        return (true, "Removed: \(name). Say so in a few words.")
    }
    func repertoireTool(_ name: String, _ args: [String: Any]) -> (Bool, String) {
        if name == "repertoire_list" {
            let kept = book.kept.map { s in "- \(s.name): \(s.about.isEmpty ? s.name : s.about); fits \(s.when.joined(separator: ", "))" + (s.uses.isEmpty ? "" : "; used for \(s.uses.joined(separator: ", "))") }
            return (true, "Its own (always kept):\n" + playable.map { "- \($0.name): \($0.about.isEmpty ? $0.name : $0.about) (\($0.uses))" }.joined(separator: "\n")
                    + "\nScenes it made up and the user kept:\n" + (kept.isEmpty ? "none yet" : kept.joined(separator: "\n")))
        }
        let scene = (args["name"] as? String ?? "").lowercased(), moment = args["moment"] as? String ?? ""
        guard let sketch = book.kept.first(where: { $0.name == scene }) else { return (false, "No kept scene is called \(scene).") }
        defer { objectWillChange.send() }
        switch args["action"] as? String {
        case "use": return book.use(scene, for: moment, on: true) ? (true, "\(scene) is now used for \(moment).") : (false, "Name a moment: goodbye, celebration or timer.")
        case "unuse": return book.use(scene, for: moment, on: false) ? (true, "\(scene) is no longer used for \(moment).") : (false, "Name a moment: goodbye, celebration or timer.")
        case "forget": return book.remove(scene) ? { sendPersona(); return (true, "Forgot \(scene).") }() : (false, "\(scene) is used for \(sketch.uses.joined(separator: ", ")): take it off first.")
        default: return (false, "Unknown action.")
        }
    }
    // The app's own short line, said unasked, so it passes the gate (Unasked.swift); held, its facts reach the next request.
    @discardableResult func moveLine(_ facts: String, _ fallback: String, now: Date = Date()) -> Bool {
        guard !busy, !speaking, hiding == nil, chase == nil, approvals.isEmpty, questions.isEmpty, notices.isEmpty else { return false }
        // An answer on screen not read yet: the line can't show, so its facts wait for the next request.
        if urgent || unread { holdUnasked(facts, why: "an answer on screen not read yet", now: now); return false }
        guard mayGoUnasked(facts, now: now) else { return false }
        showMoveLine(fallback)
        return true
    }
    func showMoveLine(_ line: String) {
        guard !busy, !speaking, !urgent, !unread, hiding == nil, chase == nil, approvals.isEmpty, questions.isEmpty, notices.isEmpty else { return }
        text = line; resultShownUntil = Date().addingTimeInterval(7)
        if !inCallNow { speaker.say(line) }
    }
    // The app's moments that a kept scene can stand in for (Repertoire.events).
    @discardableResult func actOut(_ event: String, now: Date = Date()) -> Bool {
        guard preference("performances", true), !reduceMotion(), hiding == nil, chase == nil, leftAt == nil, let sketch = book.forEvent(event) else { return false }
        play(sketch, asked: false, now: now)
        return true
    }
}
