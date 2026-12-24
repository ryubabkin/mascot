import Foundation

// Part of the Model (Model.swift): what is around it, as numbers and plain words. The whole state goes to
// the deciders with each `around` message, beside the conversation and never into it. Nothing here
// concludes anything: no "late", no "low"; what the sound is like is Apple's classifier's labels with their confidence
// (SoundKind), not a verdict; the deciders judge.
@MainActor extension Model {
    // Sound output from other apps: when it began, which apps, and when it last stopped. macOS says only that an app's
    // output is running, not that anything is heard. Its own voice doesn't count, nor a process with no bundle id (the
    // `say` command's, for one). Time output before exposing it to any consumer, including unrelated looks.
    func hearSound(_ apps: [Sound.App], now: Date) {
        let sources = Set(apps.filter { $0.playing && !$0.bundle.isEmpty && !$0.bundle.lowercased().hasPrefix("local.buddy") }.map(\.bundle))
        soundStarts = soundStarts.filter { sources.contains($0.key) && $0.value <= now }
        for source in sources where soundStarts[source] == nil { soundStarts[source] = now }
        // A confirmed source can resume across a short gap between songs.
        let steady = soundStarts.filter { now.timeIntervalSince($0.value) >= Self.soundSteady || (soundSources.contains($0.key) && now.timeIntervalSince(soundQuietSince ?? now) < Self.soundQuietAfter) }
        if let first = steady.values.min() {
            if soundSince == nil { soundSince = first }
            soundQuietSince = nil
            soundSources = Set(steady.keys)
            soundApps = Array(Set(steady.keys.map { Sound.name(of: $0) })).sorted()
        } else if let since = soundSince {
            let quiet = soundQuietSince ?? now
            soundQuietSince = quiet
            if now.timeIntervalSince(quiet) >= Self.soundQuietAfter {
                soundEnded = (quiet, max(0, Int(quiet.timeIntervalSince(since) / 60)))
                soundSince = nil; soundQuietSince = nil; soundApps = []; soundSources = []
            }
        }
    }

    // MARK: Looks. Every change brings a look at once; the look decides whether
    // to act, now or later, and when to look again. Code senses and tells; it decides nothing about timing. What stays
    // here: the sound sense confirms a sound for a few seconds (a pause between two songs is not a change), a look
    // waits while the user is in a request (listening, answering, speaking) or a game, and comes when it ends, and
    // there are no looks on the local engine, offline or with no helper.

    static let soundSteady = 10.0                   // sound output must have run this long before it counts as started
    static let pendingKept = 40                     // changes kept for a look that skips them; the look is told the latest
    static let sleptAfter = 60.0                    // this long between two senses: the Mac slept or the app was paused

    // No look at all now: what changed is only state then.
    var lookImpossible: Bool { engine != "cloud" || !online || !(bridge.running || testSend != nil) }
    // A look waits: someone is busy with it, or it is busy itself. What changed meanwhile is told when this ends.
    // A request or a turn of its own that waits only for the user's click on its card is no reason: the look may
    // choose to remind them.
    var lookWaits: Bool {
        ((busy || eventTurn != nil) && approvals.isEmpty && questions.isEmpty) || speaking || ears.capturing || transcribing || hiding != nil || chase != nil
    }

    // The user stroking or shaking it: told at its next look, once a kind each time.
    func touched(_ kind: String, scene: (name: String, began: Date)? = nil, now: Date = Date()) {
        if !touches.contains(kind) { touches.append(kind) }
        if kind == "stroked", let last = remarks.last,
           (0...Self.shakeWindow).contains(now.timeIntervalSince(last.at)),
           !last.after.contains(where: { $0.hasPrefix("stroked ") }) {
            reacted(kind, now: now)
        }
        guard let scene else { return }
        syncBoredom(); touchWhy[kind] = boredom.touched(kind, scene: scene.name, ran: boredom.playing == scene.name ? boredom.ran / 60 : 0, now: now); saveBoredom(now: now, at: true)
    }
    // The boredom of the character it is now, loaded once it is chosen, saved now and then and at each change of scene.
    // In a self-test it is on disk only for a test that asks (boredomOnDisk), so tests don't tire each other's scenes.
    static var boredomOnDisk = !Model.underTest
    func expireReflection(now: Date) {
        guard let work = reflection, boredomFor != CharacterPack.chosen.id || now.timeIntervalSince(work.began) >= 900 else { return }
        setAside[work.id] = nil
        sceneRetire[work.id] = nil
        drawingUnasked.remove(work.id)
        reflection = nil
        boredom.drawingResult = .interrupted
        record(["event": "reflection", "kind": "interrupted"])
        saveBoredom(now: now, at: true)
    }
    func syncBoredom() {
        let id = CharacterPack.chosen.id
        guard boredomFor != id else { return }
        expireReflection(now: Date())
        sceneLearning = SceneLearning()
        if !boredomFor.isEmpty, Self.boredomOnDisk { boredom.save(boredomFor) }
        boredom = Self.boredomOnDisk ? Boredom.load(id) : Boredom(); boredomFor = id
        if boredom.drawingResult == .pending { boredom.drawingResult = .interrupted }
        boredAsked = false; boredLooked = false; handingOver = false      // the other character's set is not this one's
    }
    func saveBoredom(now: Date, at once: Bool = false) {
        guard Self.boredomOnDisk, once || now.timeIntervalSince(boredomSaved) >= 60 else { return }
        boredom.save(boredomFor, now: now); boredomSaved = now
    }
    // At each sense: the scene playing grows tired, slower while a fact its look tied it to holds; one stopped rests.
    func senseBoredom(since last: Date?, now: Date) {
        syncBoredom(); boredom.newDay(BoardMemory.dayKey(now))
        let name = pastime?.name, was = boredom.playing
        let gap = last.map { now.timeIntervalSince($0) } ?? 0
        boredom.pass(name, seconds: gap > 0 && gap <= Self.sleptAfter ? gap : 0, tied: name.map(tieHolds) ?? false, now: now)
        saveBoredom(now: now, at: was != boredom.playing)
    }
    // Whether the fact a scene is tied to holds now (ties in assistant/config/lists.json).
    func tieHolds(_ scene: String) -> Bool {
        switch driftWhile[scene] {
        case "sound": return soundSince != nil && !inCallNow
        case "away": return !userPresent()
        case "quiet hours": let q = Self.quietHours; return Self.inQuietHours(Date(), from: q.from, to: q.to)
        case "focus": return focus.map { !$0.onBreak } ?? false
        default: return false
        }
    }

    // A look's answer, applied only if it answers the latest look. While the user is in the middle of
    // something with it, the answer waits; applied later, its moment has passed: its gesture is dropped and its words
    // are told with the next request instead. Its gesture plays once where a movement may (not in a call, focus, a
    // shared screen, quiet hours or "Reduce motion") and never over a scene already playing; its words go through the
    // gate for anything unasked; the set it chose is what the body drifts among until the next look; its own time is kept.
    // The body's last choice is kept on disk (names and a number), so after a restart it carries on as its last look
    // left it until its next look, also when no look can be had then (the day's allowance spent).
    static var bodyFile: URL { Setup.profile.file("body.json") }
    // A start of the app is a fresh day for what it does by itself: the helper's count of today's tokens is cleared (a
    // product decision: a restart drops all limits).
    static var lookCount: URL { Setup.profile.file("looks-today.json") }
    static func freshLimits() { try? FileManager.default.removeItem(at: lookCount) }
    func keepBody() {
        var kept: [String: Any] = ["character": CharacterPack.chosen.id, "then": drift ?? [], "lasts": driftLasts, "while": driftWhile, "rest": driftRest, "wear": outfit.things]
        kept["wearSource"] = wearSource
        kept["wornSince"] = wornSince.mapValues { $0.timeIntervalSince1970 }
        if let off = tookOff { kept["tookOff"] = ["things": off.things, "at": off.at.timeIntervalSince1970, "afterShake": off.afterShake] }
        guard let data = try? JSONSerialization.data(withJSONObject: kept, options:.sortedKeys), data != lastBodyWrite || !FileManager.default.fileExists(atPath: Self.bodyFile.path) else { return }
        if Store.write(data, to: Self.bodyFile) { lastBodyWrite = data }
    }
    var keptBody: [String: Any]? {
        guard let data = try? Data(contentsOf: Self.bodyFile), let kept = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              kept["character"] as? String == CharacterPack.chosen.id else { return nil }
        return kept
    }
    func restoreBody(now: Date = Date()) {
        restoreWear(now: now)
        guard drift == nil, let then = (keptBody?["then"] as? [String])?.map(CharacterPack.chosen.sceneName) else { return }
        drift = then; driftRest = (keptBody?["rest"] as? NSNumber)?.doubleValue ?? 0
        driftLasts = Self.lasts(keptBody?["lasts"], of: then)
        driftWhile = Self.ties(keptBody?["while"], of: then)
    }
    // The facts scenes of its set are tied to: only for scenes of the set, and facts the app senses.
    static func ties(_ any: Any?, of then: [String]) -> [String: String] {
        let known = Setup.lists["ties"] as? [String] ?? []
        return (any as? [String: Any] ?? [:]).reduce(into: [:]) { out, t in
            if let name = then.first(where: { $0.lowercased() == t.key.lowercased() }), let fact = t.value as? String, known.contains(fact) { out[name] = fact }
        }
    }
    // How long each scene goes on, in minutes, as its look chose: only for scenes of its set, above 0.
    static func lasts(_ any: Any?, of then: [String]) -> [String: Double] {
        var out: [String: Double] = [:]
        for (name, value) in any as? [String: Any] ?? [:] {
            if let own = then.first(where: { $0.lowercased() == name.lowercased() }), let v = (value as? NSNumber)?.doubleValue, v.isFinite, v > 0 { out[own] = v }
        }
        return out
    }
    static func minutesSaid(_ m: Double) -> String {
        let r = (m * 10).rounded() / 10
        return r == r.rounded() ? "\(Int(r)) min" : String(format: "%.1f min", r)
    }
    func madeTold(_ what: String, now: Date) { lookDone = Array((lookDone + ["\(Self.hourMinute.string(from: now)), \(what)"]).suffix(6)) }
    // The holiday calendars the user ticked (Settings), by id.
    static var holidayCalendars: Set<String> { calendarIds(UserDefaults.standard.string(forKey: "holidayCalendars") ?? "") }
    static func calendarIds(_ kept: String) -> Set<String> { Set(kept.split(separator: "\n").map(String.init)) }
    func noteLookResult(_ m: [String: Any], now: Date) {
        guard let id = m["id"] as? Int, id >= lookFloor, id >= lookApplied, id <= aroundId else { return }
        if m["none"] as? Bool == true {
            switch m["reason"] as? String {
            case "error":
                let category = Self.lookFailure(m["error"] as? String ?? "")
                lookHealth.receive(id: id, outcome: "error", failure: category.isEmpty ? "other" : category, now: now)
            case "cap", "local":
                lookHealth.receive(id: id, outcome: m["reason"] as? String ?? "local", failure: nil, now: now)
            default: break
            }
        } else {
            let silent = (m["words"] as? String ?? "").isEmpty
            lookHealth.receive(id: id, outcome: silent ? "silent" : "words", failure: nil, now: now)
        }
    }

    func applyLook(_ m: [String: Any], now: Date = Date(), waited: Bool = false) {
        // Looks answer in the order they went out. One answered while a newer look is still out is applied all the same
        // (its tokens are spent, and the newer one follows); only one older than what was applied, or than another
        // character, is not.
        let id = m["id"] as? Int ?? 0
        guard !desktopUnavailable else { return }
        guard id >= lookFloor, id >= lookApplied, m["none"] as? Bool != true else {
            if m["none"] as? Bool != true { record(["event": "look applied", "kind": "dropped", "why": id < lookFloor ? "another character" : "a newer look was applied"]) }
            return
        }
        if lookWaits || listening { lookAnswer = m; record(["event": "look applied", "kind": "waits", "why": listening ? "listening" : whyBusy]); return }
        lookAnswer = nil; lookApplied = id
        // What this look did, with its own why, goes to the conversation with the next request (never to the log), so
        // "why did you dance?" has its answer.
        // Its why comes first: a line the conversation is given is cut at its end.
        var did: [String] = []
        let why = (m["why"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines), because = why.isEmpty ? "" : "(why: \(why)) "
        if let n = m["dropped"] as? Int, n > 0 { did.append("named \(n == 1 ? "a scene or a thing to wear" : "\(n) scenes or things to wear") you do not have, which were left out") }
        if let then = (m["then"] as? [String])?.map(CharacterPack.chosen.sceneName) {
            let rest = (m["rest"] as? NSNumber)?.doubleValue ?? 0, changed = drift.map { Set($0) != Set(then) } ?? true
            syncBoredom()
            boredom.history.chose(then, now: now)
            let newRest = rest.isFinite && rest >= 0 ? rest : 0      // none chosen: one after another, nothing added by code
            let lasts = Self.lasts(m["lasts"], of: then), ties = Self.ties(m["while"], of: then)
            if changed || newRest != driftRest || lasts != driftLasts || ties != driftWhile {
                let named = then.map { n in (lasts[n].map { "\(n) for \(Self.minutesSaid($0))" } ?? n) + (ties[n].map { " (tied to \($0))" } ?? "") }
                did.append(then.isEmpty ? "chose to rest" : "chose to carry on with \(named.joined(separator: ", "))\(newRest > 0 ? ", resting \(Int(newRest.rounded())) s between" : "")")
            }
            // One cut short goes on only in a set that still has it; a length chosen anew is played in full.
            if let paused = pastimePaused { pastimePaused = !then.contains(paused.name) ? nil : lasts[paused.name] != driftLasts[paused.name] ? (paused.name, 0) : paused }
            drift = then; driftRest = newRest; driftLasts = lasts; driftWhile = ties; keepBody()
            if changed { boredLooked = false }      // a new set: tired out in its turn, it asks again
            if changed {                                            // a new set takes over; the same set keeps its pace
                // The scene playing, if not in the new set, ends at the end of its round (its exit, if it has one): a motion is never cut.
                // What comes next is then the new set, at once.
                if let p = pastime, !then.contains(p.name), pastimeExit == nil {
                    pastimeNext = "look"
                    record(["event": "drift", "kind": "ends", "scene": p.name, "round": pastimeRound, "why": "its look chose other scenes"])
                }
                nextPastime = min(nextPastime, now)
            }
        }
        did += changeWear(m, requested: false, now: now)
        defer { if !did.isEmpty { lookTold(because + did.joined(separator: "; "), now: now) } }
        // When to say the next meeting, of those it was told about: its own choice, within the borders (Notices).
        // Only the newest look was asked about the meeting meetingAsked names: an older one's meeting= is for another.
        // "no" leaves it unsaid; a later look may still choose a time.
        if (m["id"] as? Int) == aroundId, m["meeting"] as? String == "no",
           let next = meetingsAhead.first(where: { Notices.noticeId($0) == meetingAsked }), next.start > now {
            if meetingsUnsaid.insert(meetingAsked).inserted {
                did.append("chose not to say the meeting at \(Self.hourMinute.string(from: next.start))")
                record(["event": "look applied", "kind": "meeting", "why": "unsaid"])
            }
        }
        if (m["id"] as? Int) == aroundId, let minutes = (m["meeting"] as? NSNumber)?.doubleValue, minutes.isFinite, minutes >= 0,
           let next = meetingsAhead.first(where: { Notices.noticeId($0) == meetingAsked }), next.start > now {
            meetingsUnsaid.remove(meetingAsked)
            meetingLeads[meetingAsked] = min(Notices.meetingHorizon, minutes * 60)
            did.append("chose to say the meeting at \(Self.hourMinute.string(from: next.start)) \(Int(minutes.rounded())) min before it starts")
            record(["event": "look applied", "kind": "meeting", "minutes": Int(minutes.rounded())])
        }
        // A card waiting: reminding the user of it is its choice, once, within the borders for anything unasked.
        if waitingSince != nil { cardJudged = true }
        if m["remind"] as? Bool == true, waitingSince != nil, nudges == 0, !speaking, preference("nudges", true) {
            if mayGoUnasked(now: now) { cardHeld = ""; remindOfCard(now: now); did.append("reminded the user of the card waiting for their answer") }
            else { cardHeld = unaskedHold(now: now) ?? "the gate" }
            record(["event": "look applied", "kind": "remind", "why": cardHeld])
        }
        lookAgain(inMinutes: (m["look"] as? NSNumber)?.doubleValue, now: now)
        lookSkips = Set((m["skip"] as? [String] ?? []).map { $0.lowercased() }).intersection(Self.changeKinds).subtracting(Self.unskippable)
        // hear=: how long a sound it has not heard yet must play before it is told, and wakes it whatever it skipped
        // (so a skip of sound declines the clips, not the music). Counted from the sound's start, over pauses between songs.
        // With no hear=, a skip of sound holds a new sound too, as it always did.
        if let hear = (m["hear"] as? NSNumber)?.doubleValue, hear.isFinite { lookHearAfter = min(max(hear, Self.soundSteady), 3600) } else { lookHearAfter = nil }
        if let face = m["face"] as? String, !face.isEmpty, !busy, eventTurn == nil { show(face: face, now: now) }      // a reply under way keeps its own
        let scene = (m["scene"] as? String ?? "").lowercased(), what = m["what"] as? String ?? "", retire = m["retire"] as? String
        var playedGesture: String?
        tellRefused = nil; letGoRefused = nil      // told once, at the look after the one it was refused at
        let spoken = !(m["words"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let playing = sceneNow(at: now) != nil || awaiting != nil || (askedMood.map { now < $0.until } ?? false)
        // Marked urgent at a look macOS's warning brought, with "Appear if urgent" on: it appears within the
        // user's borders too, its words shown under the "!", not spoken there; with no gesture named, its urgent scene.
        let urgentNow = m["urgent"] as? Bool == true && urgentAppears && (m["kinds"] as? [String] ?? []).contains(where: Self.warningKinds.contains)
        let gesture = urgentNow && scene.isEmpty && CharacterPack.chosen.said["urgent"] != nil ? "urgent" : scene
        // Its gestures are its body, as the drift is: they stop where a movement must. A new scene it starts drawing by
        // itself costs a writer and a critic, paid from the day's allowance; one drawn to answer the user is the conversation's.
        let mayGesture = urgentNow ? mayPerform && !reduceMotion() : !waited && mayMove && unaskedHold(now: now, moving: true) == nil
        // A new scene is drawn only at a look with nothing to say 
        // a remark goes with a scene it has, or none, so nothing waits. A full sketchbook needs one named to let go.
        syncBoredom()
        expireReflection(now: now)
        let delay = boredom.drawingDelay(now)
        if gesture == "new" {
            func decline(_ kind: String, _ message: String) {
                sceneRefused = message
                record(["event": "reflection", "kind": kind])
            }
            if spoken { decline("speaking", "a new scene is drawn only at a look with no words: with words, name one you have") }
            else if reflection != nil { decline("drawing", "already drawing") }
            else if let pause = reflectionPause { decline("unavailable", pause) }
            else if delay > 0 { decline("cooldown", "you draw one of your own at most once a day") }
            else if book.full && !(retire.map(book.mayRetire) ?? false) {
                decline("full", "your scenes are full (\(Sketchbook.most)): name one of your own made scenes that no moment uses, with retire=")
            } else if !mayGesture || urgentNow || what.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                decline("unavailable", "not a quiet opportunity to draw")
            } else {
                sceneRefused = nil
                boredom.beganDrawing(now)
                record(["event": "reflection", "kind": "pending"])
                saveBoredom(now: now, at: true)
                askPerformer(what, asked: true, unasked: true, retire: book.full ? retire : nil, aside: true, now: now)
                reflection = (performId, now)
                did.append("began drawing a new scene for later: \(what)")
                record(["event": "look applied", "kind": "drawing aside", "scene": "new"])
            }
        }
        else if !gesture.isEmpty {
            let why = playing ? "a scene playing" : mayGesture ? nil : waited ? "it waited for the user" : urgentNow ? (whyStill ?? "reduce motion") : whyStill ?? unaskedHold(now: now, moving: true) ?? "may not move"
            if why == nil, act(gesture, what: what, unasked: true, retire: book.full ? retire : nil, now: now) {
                let own = CharacterPack.chosen.sceneName(gesture)
                did.append("played your scene \"\(own)\"")
                playedGesture = own
                record(["event": "look applied", "kind": "gesture", "scene": logName(gesture)])
            } else { record(["event": "look applied", "kind": "no gesture", "scene": logName(gesture), "why": why ?? (gesture == "new" ? "nothing to draw" : "unknown scene")]) }
        }
        // Letting one of its own made scenes go, without drawing another: one no
        // moment of the app uses.
        // Retiring a scene is Buddy's choice. Do not teach the writer that the user rejected it.
        if gesture != "new", let retire, !retire.isEmpty {
            if book.kept.contains(where: { $0.name == retire }), book.remove(retire) {
                if performance?.name == retire { performance = nil }
                sendPersona()
                did.append("let go of your scene \"\(retire)\""); record(["event": "look applied", "kind": "let go"])
            } else { letGoRefused = "\"\(retire)\" can't be let go: it is not one of your own made scenes, or one of the app's moments uses it" }
        }
        // Before today's morning briefing a look's words are dropped, as if none were said (the old morning
        // routine); a macOS warning still goes its way.
        var words = (m["words"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !words.isEmpty, briefingAhead(now: now), !(m["kinds"] as? [String] ?? []).contains(where: Self.warningKinds.contains) {
            record(["event": "look applied", "kind": "words dropped", "why": "the briefing first", "chars": words.count]); words = ""
        }
        let items = lookItems(m["tell"], id: id, now: now)
        // A late or invalid selection must not repeat a delivered story, or borrow
        // the privileged path reserved for a macOS warning.
        if m["tell"] != nil, items.isEmpty, !words.isEmpty {
            tellRefused = Self.tellRule("your last words were not said and nothing counts as told")
        }
        if m["tell"] != nil && (items.isEmpty || urgentNow || now < inboxPausedUntil || !daytime.isEmpty) { words = "" }
        let displayReason = Self.newsDisplayReason(requested: m["shown"] as? Bool == true, enabled: speaker.enabled, hasItems: !items.isEmpty)
        let shown = !urgentNow && displayReason != nil
        let before = speaker.audioProgress
        let said = !words.isEmpty && (urgentNow ? sayUrgently(words, now: now) : sayLooking(words, waited: waited, because: because, spoken: !shown, item: items.first, now: now))
        if strangerLooks.contains(id), !words.isEmpty || !why.isEmpty { lookStranger = true }
        if said && !urgentNow {
            attention.offered(shown: shown || !speaker.enabled, sound: soundSince != nil, now: now)
        }
        if said && (shown || !items.isEmpty) {
            if let displayReason { record(["event": "delivery", "kind": "display", "why": displayReason]) }
            if items.contains(where: \.stranger) { readPage = true; lookStranger = true }
            let revisit = items.count == 1 ? (m["revisit"] as? NSNumber)?.doubleValue : nil
            if !shown { prepareDaytime(m["topics"], first:items, id:id, now:now) }
            pendingNews = NewsDelivery(numbers: items.map(\.n), fromLook: true, revisit: revisit, audio: shown ? nil : before)
            link = items.first.flatMap { $0.link.isEmpty ? nil : URL(string: $0.link) }
            did.append(shown ? "showed in your cloud, not spoken, awaiting acknowledgement" : "started a spoken update")
            if !shown && !speaking { newsAudioEnded(speaker.audioProgress, stopped: false, now: now) }
        } else if said {
            did.append(urgentNow ? "said, marked urgent: \"\(words)\"" : "said: \"\(words)\"")
            remarked("you spoke (\(words.count) characters)" + (playedGesture.map { ", playing your scene \"\($0)\"" } ?? ""), now: now)
            record(["event": "remark", "kind": "own", "tokens": (m["usage"] as? [String: Any])?["tokens"] as? Int ?? 0])
        } else if let playedGesture { actedOut("played your scene \"\(playedGesture)\"", now: now) }
        // How often it speaks up when something waits: its own choice (pace=, minutes), kept across restarts.
        if let pace = (m["pace"] as? NSNumber)?.doubleValue, pace.isFinite, pace > 0, Self.paceKept(pace) != Self.pace {
            UserDefaults.standard.set(Self.paceKept(pace), forKey: "pace")
            did.append("chose to speak up about every \(Self.minutesText(Self.pace)) when something waits")
            record(["event": "look applied", "kind": "pace", "minutes": Int(Self.pace.rounded())])
        }
        reviewQueue(after:m, now:now, acted:said && !items.isEmpty)
    }
    static let warningKinds: Set<String> = ["battery warning", "heat", "memory"]      // macOS's own warnings (8.6)
    // What always wakes it, whatever its last look chose to skip: macOS's warnings (as past the day's tokens), its own
    // chosen time, and looks becoming possible.
    static let unskippable: Set<String> = warningKinds.union(["own", "start", "meeting", "card", "wish", "not started", "bored"])
    // Every kind of change a look is told (AroundMarks adds the Mac's own): a skip names only these.
    static let changeKinds: Set<String> = warningKinds.union(["woke", "sound", "call", "quiet hours", "charger", "low power mode", "spoke", "back", "stroked", "shook", "start", "own", "meeting", "card", "weather", "holiday", "news", "pace", "focus", "claude code", "wish", "not started", "bored"])
    // Urgent words appear over what was shown, but never over a request being answered or a card waiting for a click.
    // Its urgent words come as a card of their own, as a reminder does: nothing the user has open is covered, and the
    // card comes at the first quiet moment (notify), under the "!" and not spoken within the user's borders.
    @discardableResult func sayUrgently(_ words: String, now: Date) -> Bool {
        record(["event": "look applied", "kind": "words urgent", "chars": words.count])
        waitingNotices.append(Notice(id: "look|\(now.timeIntervalSinceReferenceDate)", heading: Language.pick("It noticed", "Помічено"), title: words, detail: "", spokenAs: words))
        return true
    }
    // Its words never cover what the user has open or is in the middle of: then, as when the gate holds them, they
    // are told with the next request. Said, they are spoken (even after a typed request) and stay a moment to be read.
    // spoken false (voice="no"): shown in its cloud until the user clicks it or talks to it, with no sound.
    static func newsDisplayReason(requested: Bool, enabled: Bool, hasItems: Bool) -> String? {
        if hasItems { return enabled ? nil : "speech off" }
        return requested ? "chosen" : nil
    }
    @discardableResult func sayLooking(_ words: String, waited: Bool = false, because: String = "", spoken: Bool = true, item: Fact? = nil, now: Date) -> Bool {
        let facts = "at a look around you \(because)wanted to say: \"\(words)\""
        if waited || showsCloud || awake || unread {
            record(["event": "look applied", "kind": "words held", "why": waited ? "the user was busy" : showsCloud ? "cloud open" : awake ? "conversation open" : "unread answer", "chars": words.count])
            holdUnasked(facts, why: waited ? "the user being busy" : "something else open", now: now); return false
        }
        guard mayGoUnasked(facts, now: now) else { record(["event": "look applied", "kind": "words held", "why": unaskedHold(now: now) ?? "the gate", "chars": words.count]); return false }
        let words = daytimeWords(words, item: item)
        record(["event": "look applied", "kind": spoken ? "words said" : "words shown", "chars": words.count])
        silentTurn = false; text = words; link = nil
        if spoken {
            resultShownUntil = now.addingTimeInterval(Self.readingTime)
            // A quoted title can occupy its own sentence. Keep queued alerts in the user's language.
            speaker.say(words, always: true, ukrainian: item == nil ? nil : Language.isUkrainian)
        } else { unread = true }      // not keptAt: that times answers kept until seen
        return true
    }
    // Why the body may not move now, by name: the borders in mayMove. Nil: it may.
    var whyStill: String? {
        !preference("performances", true) ? "performances off" : engine != "cloud" ? "local engine" : !online ? "offline"
            : !approvals.isEmpty || !questions.isEmpty ? "a card waiting" : failed ? "an error" : hiding != nil ? "hiding" : chase != nil ? "a chase"
            : leftAt != nil ? "leaving" : reduceMotion() ? "reduce motion" : inCallNow ? "a call" : presenting ? "presenting" : sharedHolds ? "screen shared"
            : holdingAlerts ? "focus" : nil
    }
    // For the log: a scene by its name when the character has it (a kept one's name is its own words), and a face by
    // the words it takes.
    func logName(_ s: String) -> String {
        let n = CharacterPack.chosen.sceneName(s)
        if n.isEmpty || n == "new" || CharacterPack.chosen.said[n] != nil || Mood(rawValue: n) != nil { return n }
        return book.named(n) != nil ? "kept" : "unknown"
    }
    func logFace(_ f: String) -> String {
        guard !f.isEmpty else { return "" }
        return Expression(f).map { e in [e.eyes?.rawValue, e.mouth?.rawValue, e.sign.map { "\($0)" }].compactMap { $0 }.joined(separator: " ") } ?? "unknown"
    }
    // A state of the looks, logged once when it begins.
    func lookNote(_ kind: String, why: String) {
        guard lookNoted != kind + why else { return }
        lookNoted = kind + why; record(["event": "look held", "kind": kind, "why": why])
    }
    // Why an answer to a look waits for the user.
    var whyBusy: String {
        busy ? "a request" : eventTurn != nil ? "a turn of its own" : speaking ? "speaking" : ears.capturing || transcribing ? "hearing" : hiding != nil ? "hiding" : chase != nil ? "a chase" : "busy"
    }
    // What it did by itself at its looks goes to the conversation with the next request, so "why did you say that?" has an answer.
    func lookTold(_ what: String, now: Date) { lookDone = Array((lookDone + ["\(Self.hourMinute.string(from: now)), at a look around you \(what)"]).suffix(6)) }

    // The look again it chose at its last look (called with the answer's `look`): any number of minutes,
    // or none, and then its next look comes with the next change.
    func lookAgain(inMinutes minutes: Double?, now: Date = Date()) {
        nextLook = minutes.flatMap { $0.isFinite && $0 >= 0 ? now.addingTimeInterval($0 * 60) : nil }
    }

    // Called with each sense (every few seconds), after the state was read.
    func watchAround(now: Date) {
        guard !desktopUnavailable else { return }
        refreshWardrobe(now: now)
        if let waiting = lookAnswer {      // an answer that waited: applied once the user is free (a newer answer takes its place)
            if !lookWaits && !listening { lookAnswer = nil; applyLook(waiting, now: now, waited: true) }
        }
        var changes: [AroundChange] = []
        // Waking: a sleep macOS announced is told by its wake notice, once (the app may sense in between, in dark wakes);
        // a long gap since the last sense with no sleep announced is told too (the app was paused).
        if !slept, let last = lastWatch, now.timeIntervalSince(last) > Self.sleptAfter {
            changes.append(.init("woke", "nothing was sensed for \(Int(now.timeIntervalSince(last) / 60)) min: the Mac slept or the app was paused"))
        }
        if wokeAt != nil {
            wokeAt = nil
            if slept { slept = false; changes.append(.init("woke", "the Mac woke from sleep")) }
        }
        countScene(since: lastWatch, now: now)
        senseBoredom(since: lastWatch, now: now)
        lastWatch = now
        // Sound: started once its output has run soundSteady seconds without a pause; stopped once it has been quiet
        // soundQuietAfter (hearSound); another app taking over is a change too. In a call sound is not told.
        // What it sounds like, while it plays and not in a call; a new strongest label must hold a moment too.
        soundLike = soundKinds(soundSince != nil && !inCallNow)
        let top = soundLike.first?.name ?? ""
        if top != soundKindSeen.top { soundKindSeen = (top, now) }
        let like = soundLike.isEmpty ? "" : "; it sounds like \(SoundKind.words(soundLike))"
        if (soundSince != nil) != soundNoted { soundNoted = soundSince != nil; record(["event": "sense", "kind": soundNoted ? "sound on" : "sound off", "apps": soundApps.count, "why": inCallNow ? "in a call: not told" : ""]) }
        if !inCallNow {
            if soundSince != nil, soundQuietSince == nil,
               !soundTold.isEmpty || lookHearAfter == nil || now.timeIntervalSince(soundSince ?? now) >= lookHearAfter ?? 0,
               soundTold != soundApps {
                let from = soundApps.joined(separator: " and ")
                var change = soundTold.isEmpty ? AroundChange("sound", "sound output started, from \(from)\(like)") : AroundChange("sound", "sound output now comes from \(from)\(like)")
                change.wakes = soundTold.isEmpty && lookHearAfter != nil      // a sound it has not heard yet, past the time its look chose
                changes.append(change)
                record(["event": "sense", "kind": soundTold.isEmpty ? "sound started" : "sound from other apps", "apps": soundApps.count, "detail": top])
                heardLabels = top.isEmpty ? [] : [top]
                soundTold = soundApps; soundKindTold = soundLike.prefix(3).map(\.name)
            } else if !soundTold.isEmpty, !top.isEmpty, soundKindTold.first != top, now.timeIntervalSince(soundKindSeen.since) >= Self.soundSteady {
                // What it sounds like changed (a song ended and someone talks), or was not known when it started.
                // Report a new lead label once. When playback alternates between
                // familiar labels, respect the model's skip until the next look.
                let newLabel = heardLabels.insert(top).inserted
                var kind = AroundChange("sound", "the sound from \(soundApps.joined(separator: " and ")) now sounds like \(SoundKind.words(soundLike))"); kind.wakes = lookHeardSound && newLabel
                changes.append(kind)
                record(["event": "sense", "kind": "sound kind", "detail": top])
                soundKindTold = soundLike.prefix(3).map(\.name)
            } else if soundSince == nil, !soundTold.isEmpty || lookHeardSound {
                // A stop of the sound its last look was made in always wakes it, whatever that look skipped: what it chose
                // to do (a dance to the music) must not outlive what it chose it for.
                var stop = AroundChange("sound", "sound output stopped after running for \(soundEnded?.minutes ?? 0) min"); stop.wakes = lookHeardSound; lookHeardSound = false
                heardLabels.removeAll(); soundTold = []; soundKindTold = []; changes.append(stop)
                record(["event": "sense", "kind": "sound stopped", "minutes": soundEnded?.minutes ?? 0])
            }
        }
        // A call: sound is not sensed during it, so what played before is forgotten, and sound after it is told anew.
        if let was = aroundCall, was != inCallNow { changes.append(.init("call", inCallNow ? "a call began" : "the call ended"))
            if inCallNow { heardLabels.removeAll(); soundTold = []; soundKindTold = []; callBegan = now }
            else { if let ended = soundEnded, ended.at >= callBegan ?? now { soundEnded = nil }; callBegan = nil }      // a stop in the call was not heard
        }
        aroundCall = inCallNow
        // The user's focus timer: its start, its break and its end: what its body does meanwhile is the look's.
        let focusNow = focus.map { $0.onBreak ? "break" : "focus" } ?? "none"
        if let was = aroundFocus, was != focusNow {
            let until = focus.map { " until \(Self.hourMinute.string(from: $0.ends))" } ?? ""
            changes.append(.init("focus", focusNow == "focus" ? "the user began a focus timer\(until)" : focusNow == "break" ? "the focus timer ended; a break began\(until)" : was == "break" ? "the break ended or was stopped" : "the focus timer ended or was stopped"))
        }
        aroundFocus = focusNow
        let q = Self.quietHours, quiet = Self.inQuietHours(now, from: q.from, to: q.to)
        if let was = aroundQuiet, was != quiet { changes.append(.init("quiet hours", quiet ? "quiet hours began" : "quiet hours ended")) }
        aroundQuiet = quiet
        // The weather, for scenes: first known since the start, or a new sky outside, is a change (the temperature
        // alone goes with the state).
        // Away at night (quiet hours, or the night when none are set; nobody at the Mac), a new sky brings no look: it is
        // noted, and the next look sees it with the state (to save tokens).
        let night = q.from != q.to ? q : Self.defaultNight, awayAtNight = !userPresent() && Self.inQuietHours(now, from: night.from, to: night.to)
        if let weather, weather.sky != weatherTold {
            if !awayAtNight { changes.append(.init("weather", weatherTold == nil ? "the weather outside is known: \(weather.words)" : "the weather outside is now \(weather.sky.isEmpty ? "different" : weather.sky)")) }
            weatherTold = weather.sky
        }
        // A change in the next hours' forecast (rain coming, say) is a change too, until it starts: then the sky above is.
        // The first one known comes with the weather's own words.
        // Only a change in what is coming counts, not the same rain an hour later.
        if let weather, Weather.skiesOf(weather.ahead) != weatherAheadTold {
            if weatherAheadTold != nil, !weather.ahead.isEmpty, !awayAtNight { changes.append(.init("weather", "the forecast for the next hours changed: \(weather.ahead)")) }
            weatherAheadTold = Weather.skiesOf(weather.ahead)
        }
        let today = BoardMemory.dayKey(now) + "|" + holidays.names.joined(separator: ", ")
        if !holidays.names.isEmpty, holidaysTold != today {
            changes.append(.init("holiday", "today is \(holidays.names.joined(separator: " and "))")); holidaysTold = today
        }
        let marks = AroundMarks(macState)
        if let old = aroundSeen { changes += old.changes(to: marks) }
        aroundSeen = marks
        if spokeSinceLook { spokeSinceLook = false; changes.append(.init("spoke", "the user spoke with you")); reacted("spoke", now: now) }
        if cameBackAt != nil { cameBackAt = nil; changes.append(.init("back", "the user unlocked the Mac")) }
        for t in touches { changes.append(.init(t, (t == "stroked" ? "the user stroked you" : "the user shook you") + (touchWhy[t] ?? ""))) }      // plain facts: the look judges what they meant
        touches = []; touchWhy = [:]
        if boredAsked { boredAsked = false; changes.append(.init("bored", "no scene of your then= is rested enough to play: your body rests until you choose again")) }
        // Looks become possible (the start, back online, back on the cloud engine): that is a look too. While they
        // are not, what changes is only state, and an own look that comes due is gone.
        let possible = !lookImpossible
        if possible != aroundPossible {
            if possible {
                if aroundId == 0 { restoreBody(now: now) }
                changes.insert(.init("start", aroundId == 0 ? "your first look since the app started" : "you can look around again"), at: 0)
            }
            aroundPossible = possible
        }
        // A wake is kept for then (after sleep the network often comes back a few seconds after the first sense).
        if !possible {
            lookNote("looks off", why: engine != "cloud" ? "local engine" : !online ? "offline" : "helper not running")
            drift = nil; pastimePaused = nil; lookAnswer = nil; lookSkips = []; lookHearAfter = nil      // with no mind to choose, the body rests
            aroundPending = (aroundPending + stamped(changes, now)).filter { $0.kind == "woke" }.suffix(1)
            if let next = nextLook, now >= next { nextLook = nil }
            return
        }
        // New things to tell came into the queue (Queue.swift). What comes first in the user's order (priority 1) brings a
        // look at once; the rest wait for its pace. Whether to tell one now is the look's choice either way.
        if !factsNew.isEmpty {
            let first = briefingAhead(now: now) ? [] : factsNew.filter { Fact.categories[$0]?.priority == 1 }      // nothing to say before the briefing
            if !first.isEmpty {
                let kinds = Dictionary(grouping: first, by: { $0 }).map { "\($0.value.count) from a \($0.key)" }.sorted().joined(separator: ", ")
                changes.append(.init("news", "new things to tell came in, first in the user's order: \(kinds)"))
            }
            factsNew = []
        }
        // A queue review is separate from conversation recency.
        if paceWhy(now: now) != nil {
            let reconsidering = queueReviewAt != nil
            queueReviewAt = nil
            paceWokeAt = now
            let reason = reconsidering ? "time to reconsider the queue" : "your pace (about every \(Self.minutesText(Self.pace))) has passed"
            changes.append(.init("pace", reason + ", and \(waitingFacts(now: now).count) things wait to be told"))
        }
        // A wish of the user's about how often it speaks up, told to the conversation (board_reminders): the look sets its pace by it.
        if let w = wishNew { changes.append(.init("wish", "the user told the conversation a wish about how often you speak up: \(w)")); wishNew = nil }
        // One of the user's Claude Code sessions finished (Companion.swift): whether to tell it is the look's.
        for fact in companionFacts { changes.append(.init("claude code", fact)) }
        companionFacts = []
        // A card waiting for the user's answer: told when it begins, and when the user is back at the Mac to it.
        if let since = waitingSince {
            if !cardTold { cardTold = true; changes.append(.init("card", "a card began waiting for the user's answer")) }
            else if wasAway, userPresent(), !cardBackTold { cardBackTold = true; changes.append(.init("card", "the user is back at the Mac; the card has waited \(Self.minutes(now.timeIntervalSince(since)))")) }
        }
        // The next meeting within the hour: told once as a change (while looks can be had); when to say it is the look's choice (meeting=).
        if let next = nextMeeting(now: now), !meetingsTold.contains(Notices.noticeId(next)) {
            meetingsTold.insert(Notices.noticeId(next))
            changes.append(.init("meeting", "a meeting in the user's calendar starts at \(Self.hourMinute.string(from: next.start)), in \(Self.minutes(next.start.timeIntervalSince(now))), \(next.placeKind)"))
        }
        if let next = nextLook, now >= next { nextLook = nil; changes.append(.init("own", "the time you chose to look again")) }
        // Each change keeps the time it happened, so a look that waited says when.
        aroundPending += stamped(changes, now)
        // The helper already keeps the failed look. Merge subsequent changes at the
        // next eligible sense, without a retry timer or a burst of catch-up calls.
        if let until = lookHealth.resume, now < until,
           !aroundPending.contains(where: { Self.warningKinds.contains($0.kind) }) {
            if aroundPending.count > Self.pendingKept { aroundPending = Array(aroundPending.suffix(Self.pendingKept)) }
            if !aroundPending.isEmpty { lookNote("waits", why: "backoff") }
            return
        }
        if !aroundPending.isEmpty && lookWaits { lookNote("waits", why: whyBusy) }
        guard !aroundPending.isEmpty, !lookWaits else { return }
        // What its last look chose not to be woken by waits for its next look: the time it chose, or a change it didn't
        // skip. Each kind is still counted for the user's rhythm as it happens, and the oldest go past a border of 40.
        if aroundPending.allSatisfy({ lookSkips.contains($0.kind) && !$0.wakes }) {
            rhythm.roll(now)
            for k in Set(aroundPending.filter { !$0.counted }.map(\.kind)) { rhythm.happened(k, at: now) }
            if aroundPending.contains(where: { !$0.counted }) { rhythmChanged() }
            for i in aroundPending.indices { aroundPending[i].counted = true }
            aroundPending = Array(aroundPending.suffix(Self.pendingKept))
            lookNote("skipped", why: Set(aroundPending.map(\.kind)).sorted().joined(separator: ":"))
            return
        }
        lookNoted = ""
        let told = aroundPending; aroundPending = []; lookSkips = []; lookHearAfter = nil
        lookHeardSound = soundSince != nil && !inCallNow      // this look is made while sound plays (its state says so)
        // A sound its state shows is heard: its start, told later, would be nothing new.
        if lookHeardSound, soundTold.isEmpty { heardLabels = top.isEmpty ? [] : [top]; soundTold = soundApps; soundKindTold = soundLike.prefix(3).map(\.name) }
        aroundId += 1
        var kinds: [String] = []
        for c in told where !kinds.contains(c.kind) { kinds.append(c.kind) }
        let around = kinds.filter { $0 != "own" && $0 != "pace" }      // its own times are not something that happens around it
        rhythm.roll(now); let often = rhythm.often(around)      // how often these usually come, before this one is counted
        var counting: [String] = []
        for c in told where c.kind != "own" && c.kind != "pace" && !c.counted && !counting.contains(c.kind) { counting.append(c.kind) }
        for k in counting { rhythm.happened(k, at: now) }; rhythmChanged()
        meetingAsked = nextMeeting(now: now).map(Notices.noticeId) ?? ""
        newsPreviews = newsPreviews.filter { $0.key > aroundId - 8 }
        if let lead = newsLead, lead.look < aroundId - 1 { newsLead = nil }
        let waiting = now < inboxPausedUntil ? [] : waitingFacts(now:now)
        let preview = previewNews(waiting)
        var fields = aroundState(now: now, selection:(waiting,preview))
        if let observed = macTrends.take() { fields.append(("mac trends", observed)) }
        if aroundId == 1, let releaseContext { fields.append(("buddy update", String(releaseContext.prefix(1000)))) }
        if !often.isEmpty { fields.append(("how often these come", often)) }
        let lines = Self.packedLines(fields), state = lines.joined(separator: "; ")
        if let line = fields.first(where: { $0.key == "waiting to be told" }), state.contains("waiting to be told: " + line.value) {
            newsPreviews[aroundId] = Set(preview.map(\.n)); showed(preview)
            let live = Set(facts.map(\.n))
            newsLastPreview = newsLastPreview.filter { live.contains($0.key) }
            for item in preview { newsLastPreview[item.n] = aroundId }
            if preview.contains(where: \.stranger) { strangerLooks = Array((strangerLooks + [aroundId]).suffix(8)) }
        }
        // Only anonymous numbers and fixed categories reach the optional judge.
        let visible = newsPreviews[aroundId] ?? []
        let metadata = queueMetadata(waiting, visible:visible, now:now)
        if !waiting.isEmpty {
            record(["event":"queue", "kind":visible.isEmpty ? "omitted" : "review",
                    "pending":waiting.count, "given":visible.count,
                    "holds":preview.filter { visible.contains($0.n) && $0.stickerId != nil }.count])
        }
        send(["type": "around", "id": aroundId, "kinds": kinds, "queue": metadata, "storyTitles":storyTitles(waiting,candidates:metadata), "change": told.map(\.text).joined(separator: "; "),
              "state": state, "stateWidths": lines.map { $0.utf16.count }, "language": Language.code])
    }
    private func stamped(_ changes: [AroundChange], _ now: Date) -> [AroundChange] { changes.map { var c = $0; c.text = "\(Self.hourMinute.string(from: now)) \($0.text)"; return c } }
    static let hourMinute: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "HH:mm"; return f }()

    static func minutes(_ seconds: TimeInterval) -> String {
        let m = Int(max(0, seconds) / 60)
        return m < 1 ? "under a minute" : m < 120 ? "\(m) min" : "\(m / 60) h \(m % 60) min"
    }

    // The whole state, in order. `call` and `sound` say what the app senses; `body` how it carries on now.
    func aroundState(now: Date, selection: ([Fact],[Fact])? = nil) -> [(key: String, value: String)] {
        var s: [(key: String, value: String)] = []
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEEE d MMMM yyyy HH:mm"      // the year too: its notes name dates
        let q = Self.quietHours
        s.append(("time", f.string(from: now) + (Self.inQuietHours(now, from: q.from, to: q.to) ? " (quiet hours)" : "")))
        s.append(("battery", macState.batteryText + macState.warningText))
        if let route = signals.evidence(at: now) { s.append(("network", route)) }
        if inCallNow { s.append(("sound", "the user is in a call")) }
        else if let since = soundSince { s.append(("sound", "output from \(soundApps.joined(separator: " and ")) running for \(Self.minutes(now.timeIntervalSince(since)))"
                                                     + (soundLike.isEmpty ? ", content unknown (output alone does not establish music)" : ", sounds like \(SoundKind.words(soundLike))"))) }
        else if let ended = soundEnded, now.timeIntervalSince(ended.at) < 2 * 3600 { s.append(("sound", "none; it stopped \(Self.minutes(now.timeIntervalSince(ended.at))) ago after running for \(ended.minutes) min")) }
        else { s.append(("sound", "none")) }
        if let weather { s.append(("weather", weather.words)) }
        if let f = focus { s.append(("focus", "\(f.onBreak ? "a break" : "the user's focus timer") until \(Self.hourMinute.string(from: f.ends))")) }
        if briefingAhead(now: now) { s.append(("morning briefing", "still to come today, after the user's first words; it tells the day's news, and no words of yours are said before it")) }
        if !holidays.names.isEmpty, holidays.key.hasPrefix(BoardMemory.dayKey(now) + "|") { s.append(("today", holidays.names.joined(separator: ", ") + " (a holiday, from the user's calendar)")) }
        s.append(("Mac", macState.line))
        s.append(("last request", recentRequests.last.map { "\(Self.minutes(now.timeIntervalSince($0.at))) ago" } ?? "none since the app started"))
        s.append(("keyboard and mouse", "last used \(Int(max(0, sinceInput()) / 60)) min ago"))
        if let since = waitingSince {
            s.append(("card waiting", "for \(Self.minutes(now.timeIntervalSince(since))); the user is \(userPresent() ? "at the Mac" : "away from it")\(wasAway ? " (was away meanwhile)" : ""); \(nudges > 0 ? "you reminded them" : cardHeld.isEmpty ? "not reminded yet" : "your reminder was held: \(cardHeld)")"
                      + (cardWaits.isEmpty ? "" : "; the last cards: " + cardWaits.suffix(3).joined(separator: "; "))))
        }
        if let next = nextMeeting(now: now) {
            let chosen = meetingsUnsaid.contains(Notices.noticeId(next)) ? "you chose not to say it" : meetingLeads[Notices.noticeId(next)].map { "you chose to say it \(Int(($0 / 60).rounded())) min before" } ?? "no time chosen: it is said \(Int(Notices.meetingLead / 60)) min before"
            s.append(("next meeting", "at \(Self.hourMinute.string(from: next.start)), in \(Self.minutes(next.start.timeIntervalSince(now))), \(next.placeKind); \(chosen)"))
            if !meetingActs.isEmpty { s.append(("last meetings said", meetingActs.suffix(3).map { "\($0.before) min before, clicked after \(Self.minutes(Double($0.clicked)))" }.joined(separator: "; "))) }
        }
        if let waiting = waitingText(now: now, selection:selection) { s.append(("waiting to be told", waiting)) }
        s.append(("speaking up", paceText(now: now) + (tellRefused.map { "; \($0)" } ?? "")))
        if let evidence = attention.summary(sound: soundSince != nil, now: now) { s.append(("attention", evidence)) }
        syncBoredom()
        if let feedback = sceneLearning.summary(book.kept, now: now) { s.append(("recent scene feedback", feedback)) }
        if let recent = boredom.history.summary(for: drift, now: now) { s.append(("recent activity", recent)) }
        if let blocked = boredom.unavailable(drift ?? [], now: now) { s.append(("recovery", blocked)) }
        s.append(("your scenes", scenesText(now: now)))
        let mood = mood(at: now)
        s.append(("your body", mood == .pastime ? "passing the time: \(pastime?.name ?? "idle")\(pastime.map { p in ", \(Self.minutesSaid((pastimeBefore + max(0, now.timeIntervalSince(p.began))) / 60)) so far\(driftLasts[p.name].map { " of \(Self.minutesSaid($0))" } ?? ", no length")\(pastimeExit != nil ? ", ending" : "")" } ?? "")" : "\(mood)"))
        // The set its then= keeps (a fresh session's record no longer names it).
        if let set = drift { s.append(("your then", set.isEmpty ? "rest" : set.map { n in (driftLasts[n].map { "\(n) \(Self.minutesSaid($0))" } ?? n) + (driftWhile[n].map { " while \($0)" } ?? "") }.joined(separator: ", ") + (driftRest > 0 ? ", rest \(Int(driftRest)) s between" : ""))) }
        s.append(("boredom", (boredom.text(now: now) ?? "no scene above 10%") + "; grows \(String(format: "%.1f", boredom.grow * 100))% a minute, gone \(Self.minutes(boredom.recover * 60)) after"))
        if let touched = boredom.touchesText() { s.append(("the user's touches by scene", touched)) }
        if let looks = looksToday.text(now: now) { s.append(("looks today", looks)) }
        let when = DateFormatter(); when.locale = Locale(identifier: "en_US_POSIX"); when.dateFormat = "EEE d MMM HH:mm"
        if wearSource == "requested" || wearSource.hasPrefix("off:") || wornMaking?.source == "requested" { s.append(("wardrobe", "user choice, leave unchanged")) }
        s.append(("wearing", outfit.things.isEmpty ? "nothing" : outfit.things.map { t in t + (wornSince[t].map { " (since \(when.string(from: $0)))" } ?? "") }.joined(separator: ", ")))
        if let off = tookOff, Calendar.current.isDate(off.at, inSameDayAs: now) {
            s.append(("took off today", off.things.joined(separator: ", ") + " at \(Self.hourMinute.string(from: off.at))" + (off.afterShake ? ", at a look after the user shook you" : "")))
        }
        if let today = scenesTodayText(now: now) { s.append(("time in each scene today", today)) }
        if let missed = boredom.unplayed(CharacterPack.chosen.pastimes.map(\.name), now: now) { s.append(("pastimes not played lately", missed)) }      // last, the first left out: the state is cut at 4,000 characters
        return s
    }
    // New scenes it began drawing by itself, today.
    func scenesDrawn(now: Date) {
        let day = BoardMemory.dayKey(now), d = UserDefaults.standard
        d.set(d.string(forKey: "scenesDrawnDay") == day ? d.integer(forKey: "scenesDrawn") + 1 : 1, forKey: "scenesDrawn"); d.set(day, forKey: "scenesDrawnDay")
    }
    // Use the existing macOS sample. No polling or separate model request.
    var reflectionPause: String? {
        if !drawingAsked.isEmpty { return "a requested scene is still being prepared" }
        if resourceBudget.conserving || macState.thermal >= 2 || macState.pressure == 4 || (macState.onBattery && macState.warning >= 2) {
            return "the Mac needs to conserve resources"
        }
        return nil
    }
    func scenesText(now: Date) -> String {
        let d = UserDefaults.standard, today = d.string(forKey: "scenesDrawnDay") == BoardMemory.dayKey(now) ? d.integer(forKey: "scenesDrawn") : 0
        let cost = d.integer(forKey: "sceneTokens")
        // How often each made scene has played, most first: facts for what to do more or less, or let go.
        let plays = book.kept.sorted { $0.shown > $1.shown }.map { "\($0.name) \($0.shown)" }.joined(separator: ", ")
        // A fact the looks kept misreading: drawing is not moving, and nothing the user does stops it.
        syncBoredom()
        expireReflection(now: now)
        let nextDraw = boredom.drawingDelay(now)
        let availability = reflectionPause.map { "background drawing paused, " + $0 } ??
            (nextDraw > 0 ? "you may draw a new one again in \(Self.minutes(nextDraw))" : "you may draw a new one now")
        return "\(book.made) of \(Sketchbook.most) made\(book.full ? " (full)" : ""); drew \(today) new by yourself today; \(availability)"
            + (boredom.drawingResult.map { "; last background drawing: \($0.rawValue)" } ?? "")
            + (plays.isEmpty ? "" : "; times each made scene has played: \(plays)")
            + (cost > 0 ? "; the last one drawn cost \(cost) tokens" : "") + (sceneRefused.map { "; your last new scene was not begun: \($0)" } ?? "") + (letGoRefused.map { "; \($0)" } ?? "")
    }
    // How long each of its scenes has played today, counted at each sense while one plays (a gap where the Mac slept
    // counts nothing); kept across restarts. A fact for its looks: without it, "tire of it after a while" had nothing to
    // tire of, and one scene filled most evenings.
    func countScene(since last: Date?, now: Date) {
        let day = BoardMemory.dayKey(now)
        if sceneDay.day != day { sceneDay = (day, [:]) }
        guard let name = pastime?.name, let last, now > last, now.timeIntervalSince(last) <= Self.sleptAfter else { return }
        let before = Int((sceneDay.seconds[name] ?? 0) / 60)
        sceneDay.seconds[name, default: 0] += now.timeIntervalSince(last)
        if Int(sceneDay.seconds[name]! / 60) != before, !Model.underTest {
            UserDefaults.standard.set(["day": day, "seconds": sceneDay.seconds], forKey: "scenesToday")
        }
    }
    func scenesTodayText(now: Date) -> String? {
        guard sceneDay.day == BoardMemory.dayKey(now) else { return nil }
        let played = sceneDay.seconds.filter { $0.value >= 60 }.sorted { $0.value > $1.value }
        return played.isEmpty ? nil : played.map { "\($0.key) \(Self.minutes($0.value))" }.joined(separator: ", ")
    }
    // Node caps state at 4,000 UTF-16 units. Keep whole fields, in their original order,
    // reserving space for current constraints and feedback before long descriptions.
    static func packedState(_ fields: [(key: String, value: String)]) -> String {
        packedLines(fields).joined(separator: "; ")
    }
    private static func packedLines(_ fields: [(key: String, value: String)]) -> [String] {
        let lines = fields.map { "\($0.key): \($0.value)" }
        let full = lines.joined(separator: "; ")
        guard full.utf16.count > 4000 else { return lines }
        let priority = ["time", "battery", "sound", "focus", "morning briefing", "card waiting", "next meeting", "waiting to be told",
                        "your body", "your then", "recovery", "recent activity", "boredom", "the user's touches by scene",
                        "speaking up"]
        let first = priority.compactMap { key in fields.firstIndex { $0.key == key } }
        var keep = Set<Int>(), left = 4000 - "omitted fields: \(lines.count)".utf16.count
        for i in first + lines.indices.filter({ !first.contains($0) }) {
            let cost = lines[i].utf16.count + 2
            if cost <= left { keep.insert(i); left -= cost }
        }
        return lines.indices.filter(keep.contains).map { lines[$0] } + ["omitted fields: \(lines.count - keep.count)"]
    }
    func aroundText(now: Date) -> String { Self.packedState(aroundState(now: now)) }
}
