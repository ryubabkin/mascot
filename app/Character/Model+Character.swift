import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // MARK: What the mascot shows: its mood, being stroked or shaken, the outfit, passing the time
    func arrive(now: Date = Date()) {
        guard !busy, !speaking, leftAt == nil, hiding == nil, chase == nil, mood(at: now) != .performing else { return }
        arrivedAt = now
    }
    var mood: Mood { mood(at: Date()) }
    // What the mascot should show, most urgent first.
    // A quick expression for a reply or a look, chosen in its stage line: shown now.
    func show(face words: String, now: Date = Date()) {
        guard let face = Expression(words), preference("performances", true) else { return }
        expression = (face, now.addingTimeInterval(Expression.unsaid))
    }
    // The judge's first face goes when the reply's own comes; a face shown since by something else stays.
    func dropEarlyFace() {
        if let early = earlyFace, expression?.face == early { expression = nil }
        earlyFace = nil
    }
    func expression(at now: Date) -> Expression? { expression.flatMap { now < $0.until ? $0.face : nil } }

    func mood(at now: Date) -> Mood {
        if !dragging && hiding == nil && chase == nil && leftAt == nil {
            if tracingPose != nil && errandMood == .penning { return .penning }
            if travelDir != nil && errandMood == .running { return .running }
        }
        if leftAt != nil { return .leaving }
        if let looking = lookingAs.last { return looking }
        if !approvals.isEmpty || !questions.isEmpty || needsSpeechModel { return .asking }
        if failed && !busy { return .error }
        if listening { return .listening }
        if transcribing { return .thinking }
        if !notices.isEmpty && !busy && !speaking { return .asking }
        if hiding != nil { return .hiding }
        if now.timeIntervalSince(arrivedAt) < Self.arrivalTime && !busy { return .appearing }
        // An act where it happens: under a card, an error and listening. What ends an act ends its look at once.
        if let errandMood, hiding == nil, chase == nil, !dragging { return errandMood }
        if now < celebrateUntil { return .celebrating }
        // Stroking and shaking answer at once, also in the middle of a performance.
        if now < dizzyUntil { return .dizzy }
        if now < pettedUntil { return .petted }
        if sceneNow(at: now) != nil { return .performing }
        if let asked = askedMood, now < asked.until { return asked.mood }
        if speaking { return .talking }
        // The morning briefing still being gathered after the user has spoken shows its thinking, and so
        // does a new scene the user asked to see, also while the conversation waits for more words.
        if (briefingGathering && spokeToday || awaiting.map({ drawingWaited.contains($0.id) }) == true) && !busy { return .thinking }
        // Only when the microphone really is open (tests never open one).
        if inConversation && !busy && !quiet && (!ears.allowed || ears.isOpen) { return .listening }
        // Working on something for the user: the character's own thinking scene, whatever tool it uses.
        // A new scene it chose by itself shows nothing.
        if busy { return .thinking }
        if build != nil { return .coding }              // the builder is at work: it sits and types
        // A shared screen, or a focus timer with no look to choose (none yet, or none can be had): it works beside you,
        // now writing, now reading. In a focus timer what its body does is its look's choice.
        if presenting || sharedHolds || (holdingAlerts && (drift == nil || lookImpossible)) {
            return Int(now.timeIntervalSinceReferenceDate / 45) % 2 == 0 ? .writing : .reading
        }
        if let pastime, now < pastime.until { return .pastime }
        return .idle
    }
    func age(of mood: Mood, at now: Date) -> Double {
        if let asked = askedMood, asked.mood == mood, now < asked.until { return now.timeIntervalSince(asked.began) }
        if let act = errandScene, act.mood == mood { return now.timeIntervalSince(act.since) }
        if mood == .hiding, let hiding { return hiding.hiddenAt == nil ? now.timeIntervalSince(hiding.since) : 10 }
        if mood == .performing { return now.timeIntervalSince(performedSince) }
        if mood == .pastime, let pastime { return now.timeIntervalSince(pastime.began) }
        if mood == .appearing { return now.timeIntervalSince(arrivedAt) }
        return now.timeIntervalSince(leftAt ?? startedAt)
    }
    func petted(now: Date = Date()) {
        guard chase == nil, hiding == nil, leftAt == nil else { return }
        let was = pastime.map { ($0.name, $0.began) }
        pausePastime(now: now); pettedUntil = now.addingTimeInterval(Self.pettedTime)
        touched("stroked", scene: was, now: now)
        notice("stroked", "The user stroked you{after}.", now: now)
    }
    static let shakeWindow = 8.0
    func shaken(now: Date = Date()) {
        guard chase == nil, hiding == nil, leftAt == nil else { return }
        let was = pastime.map { ($0.name, $0.began) }
        pastime = nil; pastimePaused = nil; pettedUntil = .distantPast; dizzyUntil = now.addingTimeInterval(Self.dizzyTime)
        cancelDaytime()
        let wasSpeaking = speaking
        shakeUntil = max(shakeUntil, now.addingTimeInterval(900))
        if let batch = pendingNews {
            settleNews(.interrupted, now: now)
            if batch.audio == nil { unread = false }
            text = ""; resultShownUntil = nil
        }
        if busy && eventTurn != nil { stop(now: true) }
        else { hush(); if busy { silentTurn = true } }
        if let end = activeMeetingEnd?(now) { shakeUntil = max(shakeUntil, end) }
        if !Self.underTest { UserDefaults.standard.set(shakeUntil, forKey: "shakeUntil") }
        // Later play still makes the creature dizzy, without teaching a dislike.
        let recent = [lastAnswered, speechEnded, errandEnded, remarks.last?.at, noticeShownAt.values.max(),
                      lastPerformance?.over, was?.1].compactMap { $0 }.filter { $0 <= now }.max()
        let active = performance != nil && (lastPerformance?.over ?? .distantPast) >= now
        guard wasSpeaking || active || errandMood != nil || now.timeIntervalSince(recent ?? .distantPast) <= Self.shakeWindow else { return }
        if let recent, recent == remarks.last?.at { reacted("shook", now: now) }
        let scene = was.flatMap { $0.1 == recent ? $0 : nil }
        touched("shook", scene: scene, now: now)
        // The dizzy animation acknowledges the gesture without starting a reply.
    }
    // Called a few times a second: now and then looks at the Mac, and asks the weather.
    func notice(now: Date) {
        // Every few seconds, and at once when macOS says the sound changed (a call beginning, music starting).
        let refresh = signals.takeRefresh(at: now)
        if refresh { powerLooked = .distantPast }
        let elapsed = abs(now.timeIntervalSince(sensed))
        guard refresh || elapsed >= Self.senseEvery || (elapsed >= 0.35 && !Self.underTest && SoundWatch.shared.changed) else { return }      // the clock may be set back
        sensed = now
        signals.settle(at: now)
        if !Self.underTest {
            TimeBook.shared.tick(now: now, application: {
                guard !desktopUnavailable, !presenting, !sharedHolds, sinceInput() < 120,
                      let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier, !PrivateApps.covers(id) else { return nil }
                return id
            }, focus: focusing, busy: { activeMeetingEnd?(now) })
        }
        weatherCapability.poll(self, now: now)
        if let sense {
            let apps = sense()
            let calling = Sound.inCall(apps)
            if calling != inCallNow { inCallNow = calling; ears.refresh() }
            let wasConstrained = builderConstrained
            macState = readMac?() ?? MacState()
            macTrends.sample(macState, now: now)
            let active = busy || speaking || listening || transcribing || performance != nil
            if resourceBudget.update(macState, active: active, now: now) {
                trimFilms(count: 20, bytes: 32 * 1024 * 1024)
            }
            if wasConstrained != builderConstrained { send(["type": "builder_pressure", "constrained": builderConstrained]) }
            expireBuildReports(now: now)
            hearSound(calling ? [] : apps, now: now)      // a call is not sound playing
            watchAround(now: now)
        }
    }
    // With nothing to do and no cloud open, the body carries on as its last look chose: one of the scenes
    // it named (`drift`), then the rest it chose (`driftRest` seconds; none: one after another), then another; one
    // name repeats; none, or no look yet, rests at idle. Which of them comes next is body mechanics, like blinking.
    func passTime(now: Date) {
        if let asked = askedMood, now >= asked.until { askedMood = nil }        // a gesture it was asked for has played
        let base = mood(at: now)
        // What keeps it from carrying on, by name (logged once when it begins); nil: free.
        // The named causes come before the mood they bring (the builder's typing, a shared screen's writing and reading), so the log says the cause.
        let held: String? = reduceMotion() ? "reduce motion" : showsCloud ? "cloud open" : awake ? "conversation open" : hiding != nil ? "hiding" : chase != nil ? "a chase"
            : build != nil ? "builder at work" : inCallNow ? "a call" : presenting || sharedHolds ? (presenting ? "presenting" : "screen shared")
            : sceneWaiting.values.contains { now.timeIntervalSince($0.at) <= Stage.filmLate } ? "a film on its way"      // a kept scene's film on its way
            : !(base == .idle || (base == .pastime && pastime != nil)) ? "mood \(base.rawValue)" : nil
        // A mood of a moment (a walk, a pat) holds it too, but isn't logged: it would be most of the log.
        if let held { if !held.hasPrefix("mood ") { driftNote("held", why: held) }; if let active = pastime { boredom.history.ended(active.name, reason: "interrupted", now: now); pausePastime(now: now) }; nextPastime = now.addingTimeInterval(driftRest); return }
        if driftNoted.hasPrefix("held") { driftNote("free", why: "nothing holds it") }
        // The scene passing the time goes round its body; at the end of each round it goes on while its look's length for it
        // lasts (none given: until the next look), then its rest and another of the set. A change plays its exit first, so a
        // motion is never cut.
        var ended: String?, chosen: String?, bored = false
        // Only idle choices explicitly linked to sound depend on it. Asked performances are separate.
        func available(_ name: String) -> Bool { driftWhile[name] != "sound" || tieHolds(name) }
        if let active = pastime, !available(active.name) {
            boredom.history.ended(active.name, reason: "interrupted", now: now)
            endPastime(); nextPastime = now
        }
        if var current = pastime {
            let stages = pastimeStages(current.name)
            // Its rounds counted from when it began, so they keep in step with its picture also once its film has come.
            if pastimeExit == nil {
                let due = current.began.addingTimeInterval(stages.enter + stages.body * Double(max(1, pastimeRound)))
                if due != current.until { current.until = due; pastime = current }
            }
            guard now >= current.until else { return }
            if pastimeExit == nil {
                // A scene tired out (Boredom.swift) stops at the end of its round and hands over at once to a scene of the set
                // not tired out; with none left, its body rests and a look is asked for ("bored").
                syncBoredom()
                let tired = boredom.level(current.name, now: now) >= 1
                let lasts = !tired && (driftLasts[current.name].map { pastimeBefore + current.until.timeIntervalSince(current.began) < $0 * 60 } ?? true)
                let next = pastimeNext ?? (tired ? "look" : lasts ? current.name : "rest")
                if tired, pastimeNext == nil { handingOver = true; record(["event": "drift", "kind": "tired", "scene": current.name, "round": pastimeRound]) }
                if next == current.name, drift?.contains(current.name) == true {
                    var until = current.until
                    repeat { until = until.addingTimeInterval(stages.body); pastimeRound += 1 } while until <= now
                    pastime = (current.name, current.began, until)
                    return
                }
                pastimeNext = next
                if stages.exit > 0 {
                    pastimeExit = current.until; pastime = (current.name, current.began, current.until.addingTimeInterval(stages.exit))
                    record(["event": "drift", "kind": "exits", "scene": current.name, "round": pastimeRound, "next": next])
                    if now < current.until.addingTimeInterval(stages.exit) { return }
                }
            }
            // Its last round, or its exit, is over: the set a look chose instead comes at once; after its length, its rest.
            let next = pastimeNext; bored = handingOver
            boredom.history.ended(current.name, reason: bored ? "tired" : next == "look" ? "plan changed" : "finished", now: now)
            endPastime(); ended = current.name
            if let next, next != current.name, next != "rest", drift?.contains(next) == true, CharacterPack.chosen.said[next] != nil { chosen = next }
            else { nextPastime = next == "look" ? now : now.addingTimeInterval(driftRest) }
        }
        if drift?.isEmpty ?? true { driftNote("rests", why: drift != nil ? "its look chose rest" : lookImpossible ? "looks off" : "no look chose scenes yet") }
        guard let set = drift, !set.isEmpty else { return }
        // What was cut short goes on, if its look still wants it and it isn't tired of it.
        if pastime == nil, ended == nil, let paused = pastimePaused {
            pastimePaused = nil; syncBoredom()
            if set.contains(paused.name), available(paused.name), CharacterPack.chosen.said[paused.name] != nil, book.named(paused.name) == nil,
               boredom.level(paused.name, now: now) < 1 {
                boredom.history.resumed(paused.name)
                driftNoted = ""; record(["event": "drift", "kind": "goes on", "scene": paused.name])
                startPastime(paused.name, now: now); pastimeBefore = paused.played
                return
            }
        }
        let name: String
        if let chosen, available(chosen) { name = chosen } else {
            guard now >= nextPastime else { return }
            // In a focus timer a scene it drew itself waits (a drawn film is a performance, held there); its own scenes play.
            syncBoredom()
            let playable = set.filter { available($0) && (!holdingAlerts || book.named($0) == nil) }
            let fresh = playable.filter { boredom.level($0, now: now) < Boredom.fresh }
            if fresh.isEmpty, !playable.isEmpty {
                driftNote("rests", why: "its set is tired out")
                if !boredLooked { boredLooked = true; boredAsked = true }      // once for this set: its look chooses again
                nextPastime = now.addingTimeInterval(60); return
            }
            boredLooked = false      // something of the set rested again: tired out again, it asks again
            let choices = fresh.count > 1 ? fresh.filter { $0 != (ended ?? lastPastime) } : fresh
            guard let picked = choices.randomElement() else { return }
            name = picked
        }
        lastPastime = name      // remember the pick even if unavailable, but only count actual starts below
        if let kept = book.named(name) {                                  // a scene it made up and kept
            guard preference("performances", true) else { driftNote("skips", why: "performances off"); nextPastime = now.addingTimeInterval(driftRest); return }
            beganPastime(name, bored: bored, now: now)
            driftNoted = ""; record(["event": "drift", "kind": "plays", "scene": "kept", "rest": driftRest])
            play(kept, asked: false, now: now); boredom.played(name, seconds: pastimeStages(name).body, now: now)
            nextPastime = now.addingTimeInterval(driftRest)      // counted again from when its film has played
        } else if CharacterPack.chosen.said[name] != nil {                // a pastime, or a mood of its own such as dancing or idle
            beganPastime(name, bored: bored, now: now)
            driftNoted = ""; record(["event": "drift", "kind": "plays", "scene": name, "rest": driftRest])
            startPastime(name, now: now)
        } else {                                                          // a name it no longer has
            driftNote("skips", why: "a scene it does not have")
            nextPastime = now.addingTimeInterval(driftRest)
        }
    }
    private func beganPastime(_ name: String, bored: Bool, now: Date) {
        boredom.began(bored: bored, now: now)
        boredom.history.started(name, now: now)
    }
    private func startPastime(_ name: String, now: Date) {
        let stages = pastimeStages(name)
        pastime = (name, now, now.addingTimeInterval(stages.enter + stages.body)); pastimeRound = 1; pastimeExit = nil; pastimeNext = nil; pastimeBefore = 0
        pastimePaused = nil
    }
    func endPastime() { pastime = nil; pastimeExit = nil; pastimeNext = nil; pastimeRound = 0; pastimeBefore = 0; handingOver = false }
    // Cut short, not given up: passTime takes it up again. One already on its way out (its length over, another set chosen,
    // tired) has ended.
    func pausePastime(now: Date) {
        if let p = pastime, pastimeExit == nil, pastimeNext == nil { pastimePaused = (p.name, pastimeBefore + max(0, now.timeIntervalSince(p.began))) }
        endPastime()
    }
    // Its entry, the body that goes round and its exit, from its film as last drawn; before that comes, its script's length
    // as the body.
    func pastimeStages(_ name: String) -> (enter: Double, body: Double, exit: Double) {
        let key = "\(CharacterPack.chosen.id)/\(name)"
        if let film = films.first(where: { $0.key == key || $0.key.hasPrefix(key + " ") })?.value { return (film.enter, film.body, film.exit) }
        let seconds = CharacterPack.chosen.said[name]?.seconds ?? 0
        return (0, seconds > 0 ? seconds : Repertoire.shown, 0)
    }
    // Where in its film the scene passing the time is: its entry once, then its body round and round, then its exit.
    func pastimePosition(_ film: Film, at now: Date) -> Double {
        guard let p = pastime else { return 0 }
        if let exitAt = pastimeExit { return film.seconds - film.exit + max(0, now.timeIntervalSince(exitAt)) }
        let t = max(0, now.timeIntervalSince(p.began))
        return t < film.enter ? t : film.enter + (t - film.enter).truncatingRemainder(dividingBy: film.body)
    }
    // Asked at every frame: the moment a scene passing the time ends, what comes next is chosen then, not at the next
    // tick (four times a second), so the next round, or a scene with no rest, follows with no moment of standing by.
    func sceneEnded(now: Date) {
        if let p = pastime, now >= p.until { passTime(now: now) }
    }
    // A state of the drift, logged once when it begins.
    func driftNote(_ kind: String, why: String) {
        guard UsageLog.enabled, driftNoted != kind + why else { return }      // debug turned on mid-state logs it then
        driftNoted = kind + why; record(["event": "drift", "kind": kind, "why": why])
    }
}
