// Part of the Model (Model.swift): the request flow. Calling it, sending a request, receiving the helper's messages,
// the tick, approvals and questions.
import SwiftUI

extension Model {
    func usedPrivately(_ name: String) {
        if name == Self.listenTool { soundHeard = true }
        if name == "mcp__mac__look_at_screen" || name == Self.listenTool { screenSeen = true }
        else if !Stage.harmlessTools.contains(name) { privateTalk = true }
        if name == "WebFetch" { readPage = true }
    }
    func holdCard(_ m: [String: Any]) {
        heldCards.append(m)
        if heldCards.count == 1 { speaker.say(Language.pick("A grown-up is needed: I have something to ask.", "Потрібен дорослий: я маю щось запитати.")) }
    }
    func releaseHeldCards() {
        guard hiding == nil, !hidingSoon, chase == nil, !heldCards.isEmpty else { return }
        Task { @MainActor in
            guard hiding == nil, !hidingSoon, chase == nil, !heldCards.isEmpty else { return }
            let held = heldCards; heldCards = []
            cardsWaitUntil = Date().addingTimeInterval(Self.cardPause)
            for m in held { receive(m) }
        }
    }


    // One click on the mascot does the obvious thing: stop, close the cloud, go to sleep or wake up.
    func clicked() {
        defer { releaseKeyboard?() }
        pastime = nil
        if heldRequest != nil { heldRequest = nil; clearAnswer(); return }      // a request on hold is called off
        if reportOpen && !busy && approvals.isEmpty && questions.isEmpty && notices.isEmpty { reportOpen = false; return }
        if chase != nil { endChase(); return }
        if hiding != nil || hidingSoon { stopHiding(); return }
        if !notices.isEmpty { acknowledge(); return }
        if typing { cancelTyping(); return }
        if transcribing { sleep(); return }
        if clip != nil { clip = nil; typed = ""; return }
        if screenshot != nil { dismissScreenshot(); return }
        if unread && !busy { if !buddyHidden { attention.react(.acknowledged, now: Date()) }; acknowledgeNews(now: Date()); unread = false; speaker.stop(); sleep(); return }
        if ears.capturing { ears.finishUtterance() }
        else if busy { stop() }
        else if speaking { if !buddyHidden { attention.react(.stopped, now: Date()) }; hush() }
        else if let answer = nonverbal, let asked = askedMood, asked.began == answer.began, asked.until > Date() { endNonverbal() }
        else if awake { sleep() }
        else if !text.isEmpty || !hours.isEmpty || card != nil { clearAnswer() }
        else if !attachments.isEmpty { attachments = []; typed = "" }
    }

    // Called by holding Fn or a double click on the mascot: open the microphone and
    // listen. While nothing is always listening, this is the only thing that opens it.
    func summon(now: Date = Date()) {
        cancelDaytime()
        markEarlyMorning(now: now)
        watchSharing(now: now)
        yieldEvent()
        guard !busy, !ears.capturing, !transcribing else { return }
        if chase != nil { endChase() }
        if hiding != nil { stopHiding() }
        acknowledgeNews(now: now)
        speaker.stop()                       // never listen to herself
        quiet = false; speaker.muted = false; typing = false; typed = ""; heldTurn = false; calledNow = true
        if !awake { clearAnswer(); unread = false }
        awake = true
        awakeUntil = now.addingTimeInterval(wakeEnabled ? max(followUp, 10) : Self.callWait)
        chimeWhenReady = true                // once the microphone is open, so no words are lost
        ears.prepare()
        warmSession()
        showSelection()
        ears.forgiveFailures(); micTrouble = nil; ringing = nil
        if ears.healthy { chime() }
        else if ears.isOpen { ears.reopen() }
        else { ears.refresh() }
    }

    // Called by the keyboard shortcut or the menu: a line to type in. The microphone stays closed.
    // Fn held: listen while it is down; let go: send what was said at once. Afterwards the answer
    // stays on screen as usual, but the microphone doesn't keep listening: the next request is
    // another hold (or a wake phrase).
    var inConversation: Bool { awake && !heldTurn }
    func holdToTalk(_ down: Bool, now: Date = Date()) {
        if down {
            if !typing { yieldEvent() }
            guard !typing, approvals.isEmpty, questions.isEmpty else { return }
            holding = true; heldTurn = false
            // While it works, Fn stops it and listens at once: the request ends here without waiting for the helper, so
            // the microphone opens while the key is down (busy's own didSet summons it). Its late messages are dropped.
            if busy { stop(now: true); return }
            if speaking { hush() }
            summon(now: now)
            awakeUntil = .distantFuture                 // no timeout while the key is held
        } else if holding {
            holding = false
            awakeUntil = now.addingTimeInterval(followUp)
            guard ears.isOpen || testDeliver != nil else { sleep(); return }      // let go before it could listen
            heldTurn = true
            ears.released(now: now)
            ears.refresh()
        }
    }

    // Fn turned out to be part of a shortcut: nothing is sent.
    func holdCancelled() {
        guard holding else { return }
        holding = false; sleep()
    }

    func summonTyping(now: Date = Date()) {
        cancelDaytime()
        if typing { cancelTyping(); return }
        watchSharing(now: now)
        yieldEvent()
        guard !busy, approvals.isEmpty, questions.isEmpty else { return }
        if chase != nil { endChase() }
        if hiding != nil { stopHiding() }
        acknowledgeNews(now: now)
        speaker.stop(); ears.endCapture(); input = ""; ears.forget()
        // Within a conversation the last answer stays above the line.
        if !awake { clearAnswer(); unread = false }
        quiet = true; awake = true; chimeWhenReady = false
        showSelection()                      // read before the line takes the keyboard
        typing = true
        awakeUntil = now.addingTimeInterval(max(followUp, Self.typingTime))
        ears.refresh()
    }

    func cancelTyping() {
        guard typing else { return }
        typing = false; typed = ""; speechDraft = nil; clip = nil; clipSelected = false
        if !busy { sleep() }
    }

    func chime() {
        chimeWhenReady = false
        if testDeliver == nil && !inCallNow { NSSound(named: "Tink")?.play() }
    }

    func wake(now: Date) {
        awake = true; heldTurn = false; awakeUntil = now.addingTimeInterval(followUp)
        watchSharing(now: now)
        warmSession()
        if testDeliver == nil { NSSound(named: "Tink")?.play() }
    }


    // Dropping a file only notes its path. Whether it may be read is still decided by the security rules.
    func attach(_ urls: [URL]) -> Bool {
        if let folder = Self.characterFolder(urls) { offerCharacter(folder); return true }
        let paths = urls.filter(\.isFileURL).map { $0.standardizedFileURL.path(percentEncoded: false) }
        guard !paths.isEmpty else { return false }
        for path in paths where !attachments.contains(path) && attachments.count < 20 { attachments.append(path) }
        if !busy { clearAnswer(); notice("files", Self.filesFacts(paths)) }
        return true
    }

    // Empties the cloud of the last answer.
    // Every path that clears the cloud is the user's own doing (a click, a wake, a dropped file, a request), so a remark
    // shown, not spoken, is seen by then; an event turn of its own drops it untold first (begin).
    func clearAnswer() { cancelDaytime(); simpleReplyUntil = nil; spokeAt = nil; attention.closed(); if pendingNews != nil { settleNews(.interrupted, now: Date()); unread = false }; text = ""; offeredReplacement = nil; replaceNote = nil; hours = []; card = nil; failed = false; place = nil; link = nil; urgent = false; partsWaiting = [] }
    // A reply in parts (<next/>, bridge/stage-filter.mjs; the morning briefing, a topic each): each later part waits until the
    // one before has been said, then takes the bubble and is said. Not spoken (typed, silent, speech off): one bubble.
    var partsSpoken: Bool { !silentTurn && !speaker.muted && (speaker.enabled || Self.underTest) }      // self-tests run with speech off
    private func popPartCues() -> [(offset: Int, action: () -> Void)] {
        let cues = partCues.removeValue(forKey: 0) ?? []
        partCues = Dictionary(uniqueKeysWithValues: partCues.map { ($0.key - 1, $0.value) })
        return cues
    }
    func nextPart() {
        guard let first = partsWaiting.first, !speaking else { return }
        if first.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {       // still coming, or a mark at the very end
            if partsWaiting.count > 1 || !busy { _ = popPartCues(); partsWaiting.removeFirst() }
            if !busy && partsWaiting.isEmpty { speaker.playback.endInput(playing: speaking) }
            return
        }
        let cues = popPartCues()
        partsWaiting.removeFirst(); text = first
        speaker.newPart()
        var start = first.startIndex
        for cue in cues {
            let end = first.index(first.startIndex, offsetBy: min(cue.offset, first.count))
            speaker.feed(String(first[start..<end]))
            speaker.cueNextPhrase(cue.action)
            start = end
        }
        speaker.feed(String(first[start...]))
        if !partsWaiting.isEmpty || !busy { speaker.flush() }      // whole unless it is still coming
        if !busy && partsWaiting.isEmpty { speaker.playback.endInput(playing: speaking) }
    }
    // Once it has said its answer aloud, the words leave the cloud. What wasn't
    // spoken stays: a typed conversation, a card or list, a silent result, an alert, anything waiting for a click, and
    // an answer too long to say whole ("the rest is on screen"), for the user to read the rest.
    static let afterSpeaking = 1.5
    func dropSpokenAnswer() {
        // Words with a link under them (show_link, or news its look told) stay for the click.
        guard !busy, !speaking, !text.isEmpty, link == nil, offeredReplacement == nil, !speaker.muted, !speaker.cutShort, !silentTurn, !unread, !urgent, card == nil, hours.isEmpty, approvals.isEmpty, questions.isEmpty, notices.isEmpty,
              !typing, clip == nil, screenshot == nil, attachments.isEmpty, hiding == nil, chase == nil, !failed else { return }
        text = ""; link = nil; resultShownUntil = nil; simpleReplyUntil = nil
    }

    // Give a small informational reply reading time even when no audio callback arrives.
    // Keep interactive, unread, interrupted and multi-part replies available.
    func scheduleSimpleReply(now: Date) {
        guard !unread, !urgent, !silentReply, !silentTurn, !failed, !speaker.cutShort,
              partsWaiting.isEmpty, eventTurn == nil, pendingNews == nil, morningActive == nil,
              !text.isEmpty || card != nil else { return }
        var length = text.count
        if let card {
            guard card.kind == "list", card.items.count <= 5 else { return }
            length += card.title.count + card.note.count
            for item in card.items { length += item.text.count + item.detail.count + item.when.count }
        }
        guard length <= 320 else { return }
        simpleReplyUntil = now.addingTimeInterval(max(Self.readingTime, Double(length) / 12))
    }

    func expireSimpleReply(now: Date) {
        guard let until = simpleReplyUntil, now >= until, !busy, !speaking, !buddyHidden,
              !speaker.cutShort, !unread, !urgent, !failed, !typing, !transcribing,
              approvals.isEmpty, questions.isEmpty, notices.isEmpty, attachments.isEmpty,
              partsWaiting.isEmpty, hours.isEmpty, link == nil, place == nil, offeredReplacement == nil,
              clip == nil, screenshot == nil, pendingNews == nil, characterOffer == nil else { return }
        clearAnswer()
    }

    func detach(_ path: String) { attachments.removeAll { $0 == path }; if attachments.isEmpty { typed = "" } }

    func sendTyped() {
        yieldEvent()
        guard !busy, !typed.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if speechDraft == nil, wordBook.data.learn, !wordBook.scope.isEmpty, !privateTalk, !requestPrivate, !sharedHolds, !presenting,
           attachments.isEmpty, clip == nil, screenshot == nil, !overheardNext {
            wordBook.edit { $0.observe(typed, language:Language.code, scope:wordBook.scope, turn:UUID(), now:Date()) }
        }
        speechDraft = nil
        ears.endCapture(); input = typed; typing = false; typed = ""; quiet = true
        submit()
    }

    // Deliberately bypass the retry queue, clipboard, attachments and briefing.
    func askOnce(_ question: String, notes: [String], openedAt: Int) {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, openedAt == turn, engine == "cloud", online, !busy, !presenting else { return }
        lastRequest = ""; lastCanHold = false; lastFiles = []
        quiet = true; awake = true
        begin(q, Language.pick("Thinking…", "Думаю…"))
        requestPrivate = true
        do {
            try connect()
            send(["type": "user", "turn": turn, "text": q, "language": Language.code,
                  "private": true, "onceNotes": notes])
        } catch { fail(error.localizedDescription) }
    }

    func submit() { submit(voiceEnd: nil) }
    func submit(voiceEnd: TimeInterval?) {
        cancelDaytime()
        let q = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty { pauseMorning(); yieldEvent() }
        guard !q.isEmpty, !busy else { return }
        acknowledgeNews(now: Date())
        input = ""
        // A request keeps the conversation open; the cloud closes when it goes back to sleep.
        awake = true; awakeUntil = Date().addingTimeInterval(followUp)
        if hiding != nil { stopHiding() }
        if chase != nil { endChase() }
        typing = false; ears.forget()
        // Under the shown selection or copied text, a request is about it, however it came (typed, spoken): as its buttons
        // and its own typing line are. Not words overheard (said without calling it): those never take
        // the text along. With no connection the words are held as said, as before, instead of lost with the card.
        if clipShown, !overheardNext, engine != "cloud" || online, askAboutClip(q) { return }
        // A shortcut, or the conversation. "Stop" is the other shortcut, taken where speech is heard (WakePhrase.isStop).
        if attachments.isEmpty, let words = VoiceNote.parse(q) { saveNote(q, words); return }
        deliverRequest(q, canHold: attachments.isEmpty, voiceEnd: voiceEnd)
    }

    // MARK: Maps

    // Straight to today's note: Claude isn't asked, and the words don't leave the Mac.
    func saveNote(_ question: String, _ words: String) {
        record(["event": "local", "kind": "voice note"])
        clip = nil; clipSelected = false; screenshot = nil; lastRequest = ""
        begin(question, Language.pick("Saving the note...", "Записую..."))
        do {
            try connect()
            send(["type": "note", "text": words, "title": VoiceNote.title(words), "language": Language.code, "turn": turn])
        } catch { fail(error.localizedDescription) }
    }

    // Sends to Claude (with the quick judge on, the helper may also do a simple action at once: bridge/jev.mjs).
    // canHold: a request said or typed as it is, which may wait for the connection; a button's action doesn't (its mode would be lost).
    func deliverRequest(_ q: String, canHold: Bool, counted: Bool = false, resent: Bool = false, voiceEnd: TimeInterval? = nil) {
        defer { selectionUnread = nil }      // told once, with this request
        offeredReplacement = nil
        lastRequest = q; lastCanHold = canHold || resent; lastFiles = attachments; clip = nil; screenshot = nil      // resent: a held one, which may be held again
        // Checked before anything is marked as running.
        if engine == "cloud" && !online { onHold("There's no connection, so I can't reach Claude.", request: canHold ? q : nil); return }
        // The user's first words may start their day; the morning briefing is gathered at the next tick.
        noteDayStart(now: Date()); boardLooked = .distantPast
        // Counted once it goes (a held request comes here again); its files belong to it, so another file is another request.
        if !counted {
            let asked = ([q.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)] + lastFiles).joined(separator: "\n")
            recentRequests = Array((recentRequests + [(asked, Date())]).suffix(30))
            rhythm.request(at: Date()); rhythmChanged()
        }
        begin(q, freshPending ? Self.freshLine : "On it...", direct: !overheardNext && !resent)
        let start = ProcessInfo.processInfo.systemUptime
        var requestLog: [String: Any] = ["event": "request", "engine": engine, "turn": turn]
        if UsageLog.enabled, let voiceEnd, voiceEnd >= 0, voiceEnd <= start {
            requestLog["voice_to_request_ms"] = Int((start - voiceEnd) * 1000)
        }
        record(requestLog)
        if UsageLog.enabled {
            let id = turn
            speaker.onPhase = { [weak self] phase in
                guard let self, self.turn == id else { return }
                let ms = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
                // File I/O must not hold up a cue or audio playback.
                DispatchQueue.main.async { [weak self] in
                    self?.record(["event": "latency", "turn": id, "kind": phase, "ms": ms])
                }
            }
        }
        freshPending = false
        // Files, and text that was selected or copied, are private.
        requestPrivate = !lastFiles.isEmpty || q.contains(TextAction.dataMarker)
        if requestPrivate { privateTalk = true }
        // What happened while it hid and wasn't told yet comes with the request.
        if !hidingNews.isEmpty { holdUnasked(hidingNews.joined(separator: " "), why: "the request came first", now: Date()); hidingNews = [] }
        // The morning briefing, ready when the user's words come: told in the same answer, so it greets them once.
        if canHold && !requestPrivate && !overheardNext { markEarlyMorning(now: Date()) }
        let briefing = briefingWithRequest(canHold: canHold, now: Date())
        if briefing != nil { briefingTurn = turn }
        do {
            try connect()
            var request: [String: Any] = ["type": "user", "turn": turn, "text": q, "language": Language.code, "briefing": briefing ?? "",
                  "offline": !online, "files": lastFiles, "body": preference("performances", true), "status": status(now: Date()),
                  "projects": BuilderFolders.all, "builderConstrained": builderConstrained, "builderModel": BuilderFolders.model, "builderAdvisor": BuilderFolders.advisor, "held": heldUnasked, "looks": lookDone,
                  "connectorsOff": Connectors.off, "overheard": overheardNext, "private": requestPrivate]
            if !overheardNext, !presenting { request["responsePreferences"] = ResponsePreferences.shared.context(now: Date()) }
            let eligible = canHold && !privateTalk && !requestPrivate && !overheardNext && !resent && lastFiles.isEmpty && online && engine == "cloud"
            if attention.request(turn: turn, eligible: eligible, now: Date()) { request["attention"] = true }
            if sceneLearning.request(turn: turn, eligible: eligible, now: Date()) { request["sceneFeedback"] = true }
            let position = speaker.playback.take()
            if canHold && !privateTalk && !overheardNext && !resent {
                request["playback"] = position
                speaker.playback.begin()
            }
            send(request)
            if !overheardNext && !resent { interruptedTopic = nil }
            if lookStranger && (!lookDone.isEmpty || !heldUnasked.isEmpty) { readPage = true }
            lookStranger = false
            overheardTurn = overheardNext; overheardNext = false
            heldUnasked = []; lookDone = []
            attachments = []; typed = ""
        } catch { fail(error.localizedDescription) }
    }

    func begin(_ question: String, _ placeholder: String, fresh: Bool = true, direct: Bool = false) {
        speaker.newReply()
        let demoReply = direct && presenting && !buddyHidden
        speaker.muted = (quiet && !UserDefaults.standard.bool(forKey: "speakTyped")) ||
            ((presenting || inCallNow) && !demoReply)
        clearAnswer(); unread = false; resultShownUntil = nil
        if characterOffer?.stage != .adding { characterOffer = nil }      // a new request goes first; one being added stays to say how it went
        usedTool = false; ignoreDone = false; mapAsked = false
        copyBack = nil; silentTurn = false; copied = false; translating = false; pendingGame = nil
        celebrateUntil = .distantPast; lookCalledOff = false; turnStarted = Date(); firstWords = nil; if fresh { if let event = eventTurn { send(["type": "stop", "turn": event]); eventTurn = nil }; turn += 1 }; silentReply = false; endsConversation = false; keepMarked = nil
        compacting = false; activity = placeholder; dropPerformance(); busy = true; usedSource = nil
    }

    func finish() {
        if partsWaiting.isEmpty { speaker.playback.endInput(playing: speaking) }
        if eventTurn == turn { eventTurn = nil }
        if urgent && text.isEmpty && card == nil && hours.isEmpty { urgent = false }      // nothing shown: nothing to click
        windowReview = nil; pendingLook = nil; pendingSound = nil     // a picture or sound not handed over goes with the turn
        compacting = false; busy = false; activity = ""; approvals.removeAll { !$0.builder }; questions.removeAll { !$0.builder }
        onTurnEnd?()
        applyWaitingSetup()
    }

    static func isNetworkError(_ message: String) -> Bool {
        message.range(of: "enotfound|econnrefused|econnreset|etimedout|ehostunreach|enetunreach|eai_again|fetch failed|unable to connect|could not connect|couldn't reach|connection error|network error|request timed out",
                      options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Start at login

    func fail(_ message: String) {
        endNonverbal()
        // Something it noticed by itself failed: nobody asked, so nothing is shown.
        if busy && eventTurn == turn { record(["event": "event", "kind": "failed"]); text = ""; speaker.stop(); finish(); return }
        if engine == "cloud" && busy && Self.isNetworkError(message) {
            finish()
            onHold("I couldn't reach Claude.", request: usedTool || !lastCanHold ? nil : lastRequest, counted: true)      // files or a button's mode would be lost
            return
        }
        failed = true; lastProblem = Self.clock() + ": " + String(message.prefix(200))
        text += (text.isEmpty ? "" : "\n\n") + "Something went wrong: \(message)"
        speaker.stop(); speaker.say(Language.pick("Something went wrong. The details are on screen.", "Щось пішло не так. Подробиці на екрані."))
        finish()
    }

    // One line in the usage log, if debug mode is on. Only names and numbers get through.
    // The helper sends a fixed label. Never copy arbitrary text from an older helper into the log.
    static func lookFailure(_ error: String) -> String {
        switch error {
        case "", "rate limit", "overloaded", "auth", "network", "timeout", "session ended", "no stage line", "other":
            return error
        default:
            let text = error.lowercased()
            if text.contains("429") || text.contains("rate_limit") || text.contains("rate limit") { return "rate limit" }
            if text.contains("session ended") { return "session ended" }
            if text.contains("no stage line") { return "no stage line" }
            if text.contains("timed out") { return "timeout" }
            return "other"
        }
    }

    func record(_ fields: [String: Any]) { if UsageLog.enabled { usageLog?.add(fields) } }

    // What the assistant is told about itself with each request: how it looks and what is going on
    // around it right now, as short facts. A new kind of state only needs a line here. Nothing
    // private belongs in it: it is the app's own state, never what was read or said.
    func status(now: Date) -> [String: String] {
        var s: [String: String] = [:]
        if let slides, slides.available { s["slides"] = slides.session.status(now) }
        s["network change"] = signals.evidence(at: now)
        s["mac trends"] = macTrends.evidence
        // The stickers on the board, for a "by the way" when a request touches one and for questions about the board (the
        // remind-well skill): with how long each has been as it is, what was put off, and what was mentioned today.
        let cards = boardCapability.cards().filter { $0.state != "resolved" || boardMemory.memory[$0.id] != nil }
        let recent = recentTopic.flatMap { $0.available() && now.timeIntervalSince($0.at) >= 0 && now.timeIntervalSince($0.at) < 600 ? $0.reference.hint : nil }
        if !requestPrivate && !overheardNext && !privateTalk {
            if let recent { s["last delivered topic"] = recent }
            if !presenting && !sharedHolds, let stopped = interruptedTopic, stopped.at > (recentTopic?.at ?? .distantPast), now.timeIntervalSince(stopped.at) < 600 {
                s["interrupted inbox"] = "IDs \(stopped.ids). Use follows for details or timing. An interruption alone expresses no preference."
            }
            if now < inboxPausedUntil { s["inbox paused"] = Self.minutes(inboxPausedUntil.timeIntervalSince(now)) }
        }
        if !cards.isEmpty && Self.stickersToClaude && !boardMemory.quiet(on: now) {
            if briefingTurn != nil || briefingAhead(now: now) || morningOffer?.day == BoardMemory.dayKey(now) || recent != nil || morningPaused {
                s["stickers"] = "For sticker details call board_list. No titles in a morning briefing."
            } else {
            s["stickers"] = cards.sorted { ($0.state == "resolved" ? 1 : 0) < ($1.state == "resolved" ? 1 : 0) }.prefix(30).map { c in
                let more = boardMemory.facts(c, now: now)
                return "\(c.number > 0 ? "#\(c.number) " : "")\(c.title) (\(c.state == "active" ? "in progress" : c.state)\(c.importance == "normal" ? "" : ", \(c.importance) importance")\(c.colour.isEmpty ? "" : ", \(c.colour)")\(c.due.isEmpty ? "" : ", due \(c.due)")\(more.isEmpty ? "" : ", " + more))"
            }.joined(separator: "; ")
            }
        } else if boardMemory.quiet(on: now) { s["sticker reminders"] = "quiet for the rest of today, the user asked" }
        let drawing = whiteboard.hidden ? [] : whiteboard.showing
        if !drawing.isEmpty {
            let begun = drawing.contains { ($0.progress ?? ($0.since == nil ? 0 : 1)) > 0 }
            let done = drawing.allSatisfy { $0.complete(at: now) } && inkRequests.isEmpty
            let state = done ? "your marks are on the screen now" : begun ? "drawing unfinished" : "drawing queued"
            let kinds = drawing.suffix(3).reversed().map { $0.mark.kind.rawValue }.joined(separator: ", ")
            s["drawing"] = "\(state), \(drawing.count) marks, newest first, \(kinds). Clear that refers to ink, clear_marks."
        }
        if morningPaused && !morningQueue.isEmpty && !requestPrivate && !overheardNext {
            s["briefing paused"] = "Only after user consent, call briefing resume. Use skip or end on request. Do not read from memory."
        }
        if let coming = briefingComing(now: now) { s["morning briefing"] = coming }
        // A new scene it asked for and is still waiting for, so it knows one is on the way.
        if let heldTool, heldTool.kind == .pencil, heldTool.fits(self) {
            s["in hand"] = heldTool.kind.rawValue + (heldTool.pose == nil ? " in transit" : " in use")
        }
        if !requestPrivate && !overheardNext && !privateTalk {
            let history = recentScenes.filter { $0.character == book.character && (0..<120).contains(now.timeIntervalSince($0.at)) }
            if !history.isEmpty {
                s["recent scenes"] = "newest first, " + history.map { String($0.name.prefix(42)) }.joined(separator: ", ")
            }
            // Status keys have a 20-character limit at the bridge. Keep both
            // pending requests visible without sending an ever-growing list.
            if !drawingAsked.isEmpty {
                let latest = drawingAsked.sorted { $0.key > $1.key }.prefix(2)
                let hints = latest.map { "\($0.value.what.prefix(42)) at \(Self.hourMinute.string(from: $0.value.at))" }
                s["pending scenes"] = "\(drawingAsked.count), newest first, " + hints.joined(separator: ", ")
            }
            if let performance, now >= performedSince, now.timeIntervalSince(performedSince) < performance.duration {
                s["playing scene"] = performance.name
            }
        }
        s["your version"] = AppVersion.label
        if let releaseContext { s["buddy update"] = releaseContext }
        s["wearing"] = outfit.things.isEmpty ? "nothing" : outfit.things.joined(separator: " and ")
        // Facts only: numbers, never a conclusion such as "low" or "late"; the time goes with every request.
        // Which app plays and the Mac's state go to the deciders only (aroundState), not into the conversation.
        if sense != nil {
            if macState.battery != nil { s["battery"] = macState.batteryText }
            if let since = soundSince, !inCallNow { s["sound"] = "output running for \(Self.minutes(now.timeIntervalSince(since)))" }
        }
        s.merge(recentFacts(now: now)) { a, _ in a }
        if !keptSeen.isEmpty { s["kept answers seen"] = "the last were seen after " + keptSeen.map { Self.minutes(Double($0)) }.joined(separator: ", ") }
        // Whether the screen can be seen now, so an earlier failure (in the history or a summary) is never taken as lasting.
        if UserDefaults.standard.bool(forKey: "lookAtScreen") {
            s["screen access"] = screenAllowed() ? "allowed: look_at_screen can take a picture now" : "refused by macOS right now: ask the user to allow Buddy in System Settings, Privacy & Security, Screen & System Audio Recording, then restart it"
        }
        // What "this" may mean: only that there is something, never what it says.
        if UserDefaults.standard.bool(forKey: "selectedText") {
            if !selectionAllowed() {
                s["selection access"] = "Unavailable. For selected text ask the user to allow Buddy in macOS Privacy and Security, Accessibility."
            } else if let n = reportedSelection()?.count, n > 0, n <= Clip.limit {
                s["selection"] = "text is selected in another app, \(n) characters; selected_text reads it"
            } else if let why = selectionUnread {
                // Told with the request of this call only (deliverRequest clears it), never as "nothing is selected" (CORE-130).
                s["selection"] = "the selection at this call couldn't be used (\(why)); if the user means it, say so and ask them to select a shorter passage"
            }
        }
        if let shot = screenshot ?? (now < recentShotUntil ? recentShot : nil), !shot.isEmpty { s["screenshot"] = "the user took one \(max(1, Int(now.timeIntervalSince(shotSeen)))) s ago; the screenshot tool gives its path" }
        if let focus { s["focus"] = (focus.onBreak ? "on a break, " : "session running, ") + "\(focus.left(now)) min left" }
        if builds.count > 1 { s["builder"] = "working on two tasks, use builder status for IDs" }
        else if let build { s["builder"] = "working on a task, \(build.minutes(now)) min so far" }
        // Not their names: those are the user's words.
        if s["repeated"] != nil && !overheardNext && !requestPrivate {
            // Original durations distinguish a repeat from a different timer with similar time left.
            let running = countdowns.filter { $0.ends > now }
            let sample = running.prefix(3).map { timer in
                let kind = timer.kind ?? "timer"
                return "\(kind) \(timer.seconds)s set \(timer.left(now))s left"
            }
            s["timers"] = running.isEmpty ? "none running" : "\(running.count) running, " + sample.joined(separator: ", ")
        } else if let soonest = countdowns.first {
            s["timers"] = "\(countdowns.count) running, the next in \(max(1, (soonest.left(now) + 59) / 60)) min"
        }
        return s
    }

    // now: the request ends here at once (Fn: the user wants to speak), not when the helper says it has stopped.
    func stop(now: Bool = false) {
        slides?.pause()
        ArchiveAccess.shared.interrupt()
        cancelDaytime()
        pauseMorning()
        endNonverbal()
        sceneWaiting.removeAll(); sceneLater = nil
        settleInk(now: Date(), cancelled: true)
        drawingWaited = []      // stopped: no longer waited for (it is still kept if it comes)
        lookNumber += 1; stopWalking()       // a move under way (a walk, a look for lines) doesn't finish into hiding
        speaker.stop(); heldRequest = nil; send(["type": "stop", "turn": turn])
        lookCalledOff = true; windowReview = nil; pendingLook = nil; pendingSound = nil    // a look or listen about to be taken, or taken and not yet handed over, is called off
        guard busy else { return }
        if now { text += (text.isEmpty ? "" : "\n\n") + "(stopped)"; turn += 1; finish(); return }
        let stopping = turn
        // The helper answers; if it can't, the request still ends here.
        Task {
            try? await Task.sleep(for: .seconds(Self.stopPatience))
            if busy && turn == stopping { text += (text.isEmpty ? "" : "\n\n") + "(stopped)"; finish() }
        }
    }
    func hush() { cancelDaytime(); pauseMorning(); speaker.stop() }

    // MARK: Event turns. Something the app noticed is told to the session as plain facts, in a turn of its own;
    // the session may answer or stay silent. Nothing shows until it says or does something.

    // kind: stroked, shaken, files, due, selection or screenshot (`eventKinds` in bridge/bridge.mjs). facts: sizes, counts and
    // app names only, never what was selected, dropped or shown.
    // silent: an urgent thing in quiet hours, a call, focus or on a shared screen; its turn is shown under the "!", not spoken.
    // Whether an event can be told now: nothing unseen is wiped by it.
    var eventsOpen: Bool {
        engine == "cloud" && !busy && eventTurn == nil && !speaking && !ears.capturing && !transcribing && (bridge.running || testSend != nil)
            && !unread && !urgent && card == nil && hours.isEmpty
    }
    @discardableResult func happened(_ kind: String, _ facts: String, silent: Bool = false) -> Bool {
        guard eventsOpen, !facts.isEmpty else { return false }
        turn += 1; eventTurn = turn; urgentEvent = silent ? turn : nil
        send(["type": "event", "projects": BuilderFolders.all, "turn": turn, "kind": kind, "facts": facts, "language": Language.code])      // what it says unasked is in the chosen language too
        return true
    }

    // What the app noticed, told as an event; each kind at most once every few seconds, so a long stroke or a burst of
    // screenshots is one event. The reflex (a face, a dizzy look, the alert itself) has already happened.
    static let eventGap = 20.0
    func notice(_ kind: String, _ facts: String, now: Date = Date()) {
        guard now.timeIntervalSince(lastEvents[kind] ?? .distantPast) >= Self.eventGap, hiding == nil, chase == nil else { return }
        // What it may be about: a scene that has just played (a new one says so), else an answer just given.
        let age = now.timeIntervalSince(lastAnswered ?? .distantPast)
        var after = age >= 0 && age <= (kind == "shaken" ? Self.shakeWindow : Self.eventGap) ? " a few seconds after your last answer" : ""
        if let last = lastPerformance, now <= last.over.addingTimeInterval(kind == "shaken" ? Self.shakeWindow : Stage.reactTime) {
            let new = last.what.scene != nil && (book.named(last.what.name)?.shown ?? 2) <= 1
            after = " right after your scene \"\(last.what.name)\"\(new ? ", which you made up just now" : "")"
        }
        let told = facts.replacingOccurrences(of: "{after}", with: after)
        // Something the user didn't just do (a reminder come due) passes the gate for anything unasked; held, it waits for the next request.
        if Self.unaskedKinds.contains(kind), let why = unaskedHold(now: now) { holdUnasked(told, why: why, now: now); lastEvents[kind] = now; return }
        if happened(kind, told) { lastEvents[kind] = now; if Self.unaskedKinds.contains(kind) { mayGoUnasked(now: now) } }      // a refused one doesn't spend the gap
    }
    static let unaskedKinds: Set<String> = ["due", "wake", "watch", "follow"]
    static func filesFacts(_ paths: [String]) -> String {
        let kinds = Array(Set(paths.map { URL(fileURLWithPath: $0).pathExtension.lowercased() }.filter { !$0.isEmpty && $0.count <= 8 })).sorted().prefix(5)
        return "The user dropped \(paths.count) \(paths.count == 1 ? "file" : "files") on you\(kinds.isEmpty ? "" : " (" + kinds.joined(separator: ", ") + ")"). You have not read them."
    }

    // The user calls or types during an event turn: it is stopped under its own number, and the user comes first.
    func yieldEvent() {
        guard let event = eventTurn, event == turn else { return }
        send(["type": "stop", "turn": event]); speaker.stop()
        eventTurn = nil; turn += 1
        if busy { finish() }
    }


    func receive(_ m: [String: Any]) {
        let string = { (key: String) in m[key] as? String ?? "" }
        let flag = { (key: String) in m[key] as? Bool ?? false }
        let id = m["id"] as? Int ?? 0
        if flag("builder"), ["permission", "question"].contains(string("type")), !string("taskId").isEmpty,
           !builds.contains(where: { $0.id == string("taskId") }) { return }
        // Late messages from an earlier request are dropped; a card it waits for is turned down.
        if let from = m["turn"] as? Int, from != turn {
            if ["permission", "question"].contains(string("type")) { send(["type": "permission", "id": id, "allow": false, "session": false]) }
            if string("type") == "app_tool" {
                if string("name") == "act" { record(["event": "act", "kind": "stays", "why": "an earlier request"]) }
                send(["type": "app_result", "id": id, "ok": false, "text": "That request is over."])
            }
            if string("type") == "tool" { usedPrivately(string("name")) }      // it may have run before the stop: its session read it
            return
        }
        // An event turn opens only when its session says or does something; a silent one never does.
        // While the user is speaking or it is talking, the event turn is stopped instead: the user comes first.
        if let from = m["turn"] as? Int, from == eventTurn, !busy {
            let type = string("type")
            if ["done", "error"].contains(type) {
                if morningActive?.turn == from {
                    if type == "done" && flag("ok") && !flag("stopped") { morningActive = nil }
                    else { pauseMorning() }
                }
                eventTurn = nil; return
            }
            let acts = (type == "delta" && !string("text").isEmpty) || (type == "stage" && !flag("silent")) || ["app_tool", "permission", "question", "card"].contains(type)
            if type == "tool" { usedPrivately(string("name")) }      // a turn that reads something and says nothing yet still has read it
            guard acts else { return }
            if ears.capturing || transcribing || speaking { yieldEvent(); if type == "app_tool" { send(["type": "app_result", "id": id, "ok": false, "text": "The user is talking."]) }; if ["permission", "question"].contains(type) { send(["type": "permission", "id": id, "allow": false, "session": false]) }; return }
            begin("", "", fresh: false)
            if urgentEvent == from { urgentEvent = nil; silentTurn = true; urgent = true }
        }
        if string("type") == "attention", let request = m["turn"] as? Int {
            attention.feedback(string("choice"), turn: request, now: Date())
            sceneLearning.feedback(string("sceneFeedback"), turn: request, now: Date())
            return
        }
        // Trouble beside the request doesn't end it.
        if string("type") == "error" && flag("aside") && busy { return }
        switch string("type") {
        case "ready":
            modelName = string("model")
            record(["event": "session", "engine": engine, "model": modelName])
        case "plan_sample":
            if engine == "cloud" { plan.receive(m, now: Date()) }
        case "context":
            let used = m["used"] as? Int ?? 0, limit = m["max"] as? Int ?? 0, percent = (m["percent"] as? Double) ?? Double(m["percent"] as? Int ?? 0)
            contextUse = Self.contextText(used: used, max: limit, percent: percent)
            // What the conversation's context is made of, in tokens: numbers only.
            if let parts = m["parts"] as? [String: Any] { record(parts.merging(["event": "context", "total": used]) { $1 }) }
        case "compacted":
            // Claude Code compacted the conversation: what it read no longer counts, unless it was read in
            // the last turns, which a compaction keeps word for word (then "ok" is false). Its size and summary stay shown.
            if flag("ok") { forgetRead() }
            var info: [String: Any] = ["event": "compacted", "ok": flag("ok")]
            if let ms = m["compact_ms"] as? Int {
                info["compact_ms"] = ms
                info["kind"] = m["requestId"] is Int ? "foreground" : "idle"
            }
            if ["on", "off", "default"].contains(string("preparation")) { info["by"] = string("preparation") }
            for key in ["before", "after"] {
                if let n = m[key] as? Int, n > 0 { info["compact_" + key] = n }
            }
            if let id = m["requestId"] as? Int { info["turn"] = id }
            record(info)
        case "memory_deleted":
            memoryDeleteFailed = !flag("ok")
            if !memoryDeleteFailed {
                forgetContext()
                heldRequest = nil
                heldUnasked = []; lookDone = []; hidingNews = []; lookStranger = false
                lookAnswer = nil; lookFloor = aroundId + 1
                if !busy { speaker.stop(); clearAnswer(); lastRequest = ""; lastFiles = [] }
                startedFresh = Self.clock() + ", memory deletion"
                memoryTidy = .idle
            }
            objectWillChange.send()
        case "memory_tidied":
            guard memoryTidy == .working else { break }
            if let before = m["before"] as? [String], let after = m["after"] as? [String] { memoryTidy = .proposed(before: before, after: after) }
            else {
                let why: String = switch m["error"] as? String {
                case "local": Language.pick("Tidying uses Claude, so it runs only with the cloud engine.", "Упорядкування використовує Claude, тож працює лише з хмарним рушієм.")
                case "empty": Language.pick("There are no cloud notes to tidy.", "Немає хмарних нотаток для впорядкування.")
                case "too_much": Language.pick("The tidy would have dropped more than half the notes, so nothing was changed.", "Упорядкування видалило б понад половину нотаток, тож нічого не змінено.")
                default: Language.pick("Tidying didn't work. Please try again later.", "Не вдалося впорядкувати. Спробуйте пізніше.")
                }
                memoryTidy = .failed(why)
            }
        case "memory_tidy_saved":
            memoryTidy = flag("ok") ? .saved : .failed(Language.pick("Not saved: the notes changed meanwhile. Tidy again.", "Не збережено: нотатки тим часом змінилися. Упорядкуйте ще раз."))
        case "noted":
            // What was added to its notes: silent; the lines are in Settings, under
            // "Memory", where they can be deleted.
            objectWillChange.send()
        case "compacting":
            if busy && !silentTurn { compacting = true }
        case "summarised":
            compacting = false
            let before = m["before"] as? Int ?? 0, after = m["after"] as? Int ?? 0
            summarised = Self.clock() + ": " + Self.thousands(before) + (after > 0 ? " down to " + Self.thousands(after) : "") + " tokens"
        case "fresh":
            forgetContext()
            if busy && requestPrivate { privateTalk = true }     // the new conversation starts with this request
            startedFresh = Self.clock() + ", the last one couldn't be taken up again"
            // Said while it works on the request, so "and the second one?" isn't a surprise.
            if busy { activity = Self.freshLine } else { freshPending = true }
        case "paragraph":
            if silentReply { break }
            if !silentTurn { speaker.flush() }
            if !text.isEmpty { text += "\n\n" }
        case "part":
            if silentReply { break }
            if !partsSpoken { if !text.isEmpty { text += "\n\n" }; break }
            speaker.flush(); partsWaiting.append("")
        case "delta":
            if silentReply { break }
            if firstWords == nil && busy { firstWords = Date(); speaker.phase("delta") }
            if !partsWaiting.isEmpty { partsWaiting[partsWaiting.count - 1] += string("text"); activity = ""; break }
            text += string("text"); activity = ""
            if !silentTurn { speaker.feed(string("text")) }
        case "card":
            if busy, let new = Card(m["card"] as? [String: Any] ?? [:]) { card = new }
        case "build":
            take(build: m)
        case "connectors":
            connectors = (m["list"] as? [[String: Any]] ?? []).map(Connector.init)
            connectorNote = flag("unavailable") ? Language.pick("Connectors are listed on the cloud engine.", "Перелік доступний для хмарного рушія.") : string("error")
        case "link":
            // Only a public https address, and only while its answer is on: the user opens it with the button.
            if busy, let url = Watch.allowedPage(string("url")) { link = url }
        case "place":
            let name = string("name").trimmingCharacters(in: .whitespacesAndNewlines)
            if busy && !name.isEmpty { place = Place(name: String(name.prefix(80)), latitude: (m["lat"] as? NSNumber)?.doubleValue, longitude: (m["lon"] as? NSNumber)?.doubleValue) }
        case "resumed":
            startedFresh = "no: continued from before the restart"
            privateTalk = m["private"] as? Bool ?? true            // the helper keeps it; with no word, the stricter
        case "server":
            let state = string("state")
            serverState = state == "starting" ? "starting..." : state == "ready" ? "started by this app" : "stopped"
            if busy && state == "starting" { activity = "Starting the local model server..." }
        case "retrying":
            // Claude Code retries for a long time. Two tries without any answer: offer the local model.
            if engine == "cloud" && busy && eventTurn == turn && (m["attempt"] as? Int ?? 0) >= 2 { send(["type": "stop", "turn": turn]); ignoreDone = true; text = ""; speaker.stop(); finish(); break }
            if engine == "cloud" && busy && (m["attempt"] as? Int ?? 0) >= 2 && (m["status"] as? Int ?? 0) == 0 {
                send(["type": "stop", "turn": turn]); ignoreDone = true
                finish()
                onHold("Claude isn't answering.", request: nil)
            }
        case "wake_judged":
            wakeJudged(id: m["id"] as? Int ?? -1, wake: flag("wake"))
        case "stage":
            if morningActive?.turn == turn, m["turn"] as? Int == turn, let ids = m["covered"] as? [Int] {
                morningActive?.part.markCoverage(ids)
            }
            if flag("cue") { receiveCue(face: string("face"), scene: string("scene")) }
            else { take(stage: m) }
        case "film":
            filmArrived(id: id, ok: flag("ok"), film: m["film"], packet: m["packet"] as? Data, unchanged: flag("unchanged"))
        case "scene":
            sceneArrived(id: id, m)
        case "characters":
            if let list = m["list"] as? [[String: Any]] { CharacterPack.setScripted(list); objectWillChange.send() }
        case "character_offer":
            characterOffered(m)
        case "character_installed":
            characterInstalled(m)
        case "worn_made":
            wornMade(m, now: Date())
        case "follows_found":
            followsFound(m, now: Date())
        case "counted":
            counted(m)
        case "spent":
            // What its own work spent from the day's allowance, by part; the log's time gives the hour.
            record(["event": "spent", "kind": string("part"), "tokens": m["tokens"] as? Int ?? 0])
        case "queue_group":
            if shareHeadlines, let id = m["id"] as? Int, id == aroundId, id >= lookFloor,
               let numbers = m["numbers"] as? [Int], let anchor = numbers.first,
               newsPreviews[id] != nil, Set(numbers).count == numbers.count,
               let i = facts.firstIndex(where: { $0.n == anchor }) {
                let checked = m["checked"] as? [Int] ?? numbers
                let live = Set(facts.filter { $0.category == "feed" && $0.available(Date()) }.map(\.n))
                guard (2...8).contains(checked.count), checked.first == anchor,
                      Set(checked).count == checked.count, Set(numbers).isSubset(of: checked),
                      Set(checked).isSubset(of: live) else { break }
                let seen = Set(facts[i].comparedWith ?? []).intersection(live)
                let peers = Set(facts[i].storyMatches ?? []).intersection(live)
                facts[i].comparedWith = seen.union(checked.dropFirst()).sorted()
                facts[i].storyMatches = peers.union(numbers.dropFirst()).sorted()
                factsChanged()
            }
        case "queue_lead":
            // A hint can only affect a future preview. It cannot authorize delivery.
            if let id = m["id"] as? Int, id == aroundId, id >= lookFloor,
               let n = m["number"] as? Int, newsPreviews[id] != nil,
               facts.contains(where: { $0.n == n && $0.available(Date()) }) {
                newsLead = (id,n)
            }
        case "looked":
            noteLookResult(m, now: Date())
            // A look's answer: logged as names and numbers, then applied.
            let usage = m["usage"] as? [String: Any]
            // What it chose: names and numbers only (its words by their length).
            // A scene by its name only when the character has it, a face by the words it takes, an error by its kind.
            let then = (m["then"] as? [String]).map { $0.isEmpty ? "rest" : $0.map(logName).joined(separator: ":") } ?? "kept"
            let failure = Self.lookFailure(string("error"))
            var lookEntry: [String: Any] = ["event": "look", "kind": (m["kinds"] as? [String] ?? []).joined(separator: ":"), "ms": usage?["ms"] as? Int ?? 0, "tokens": usage?["tokens"] as? Int ?? 0,
                    "outcome": flag("none") ? string("reason") : string("words").isEmpty ? "silent" : "words", "scene": logName(string("scene")), "then": flag("none") ? "" : then,
                    "rest": m["rest"] as? NSNumber as Any, "look": m["look"] as? NSNumber as Any, "face": logFace(string("face")), "urgent": flag("urgent") ? 1 : 0,
                    "chars": string("words").count, "noted": flag("noted") ? 1 : 0, "dropped": m["dropped"] as? NSNumber as Any, "detail": failure, "skip": (m["skip"] as? [String] ?? []).map { $0.lowercased() }.filter { Self.changeKinds.contains($0) && !Self.unskippable.contains($0) }.joined(separator: ":")]
            // The allowance already charged this look. Raw counters are diagnostic only.
            for key in ["input", "created", "cached", "output"] {
                if let n = usage?[key] as? Int, n >= 0 { lookEntry[key] = n }
            }
            if let source = usage?["session"] as? String, ["start", "reuse", "size", "instructions"].contains(source) {
                lookEntry["by"] = source
            }
            record(lookEntry)
            // A finished Claude Code session it was told of: said by the app as before when the day's allowance can't pay a look.
            if flag("none"), string("reason") == "cap" || string("reason") == "local" { companionHeld.forEach(sayCompanion) }
            if !flag("none") || string("reason") == "cap" || string("reason") == "local" { companionHeld = [] }
            applyLook(m)
        case "lessons":
            if string("character") == sketchbook.character, !string("text").isEmpty { sketchbook.setLessons(string("text")) }
        case "tool":
            usedTool = true
            if busy && !flag("subagent") { speaker.phase("tool") }
            // The words before a tool are finished: said now, not after the tool with the words that follow it.
            if !flag("subagent") && !silentTurn && !silentReply { speaker.flush() }
            record(["event": "tool", "tool": Self.label(string("name"))])
            if string("name").hasPrefix("mcp__mac__board_") { boardCapability.refresh?() }
            if let service = UsageLog.service(ofTool: string("name")) { record(["event": "service", "service": service]) }
            if string("name") == "mcp__mac__open_map" { mapAsked = true }
            usedPrivately(string("name"))
            // Its body shows thinking whatever the tool: the helper's "activity" isn't used for it.
            let first = string("detail").split(separator: "\n").first.map(String.init) ?? ""
            activity = (flag("subagent") ? "Subagent · " : "") + Self.label(string("name")) + (first.isEmpty ? "" : ": " + first)
        case "research_state":
            guard busy, (m["turn"] as? Int) == turn else { return }
            researchID = id
            researchLanes = m["active"] as? [Int] ?? []
        case "app_tool":
            appTool(m)
        case "permission":
            if slides != nil && (presenting || sharedHolds) && !flag("builder") {
                send(["type": "permission", "id": id, "allow": false, "session": false]); return
            }
            permission(m)
        case "question":
            if slides != nil && (presenting || sharedHolds) && !flag("builder") {
                send(["type":"answer", "id":id]); return
            }
            if hiding != nil || hidingSoon || chase != nil { holdCard(m); break }
            typing = false
            let items = (m["questions"] as? [[String: Any]] ?? []).map { q in
                Question(text: q["question"] as? String ?? "",
                         options: (q["options"] as? [[String: Any]] ?? []).compactMap { $0["label"] as? String },
                         multi: q["multiSelect"] as? Bool ?? false)
            }
            var texts = Set<String>()       // answers go back by question text, so each text is asked once
            questions.append(Questions(id: id, items: items.filter { texts.insert($0.text).inserted }, builder: flag("builder"), taskId: string("taskId"), project: string("project")))
            speaker.flush()
            if let first = items.first, !silentTurn { speaker.say(SpeechFilter.clean(first.text)) }
        case "cancel":
            if windowReview == id { windowReview = nil }
            approvals.removeAll { $0.id == id }; questions.removeAll { $0.id == id }
            heldCards.removeAll { ($0["id"] as? Int) == id }
        case "briefed":
            if let carried = briefingTurn, (m["turn"] as? Int ?? -1) == carried { briefingSent(now: Date()) }
        case "done":
            if morningActive?.turn == turn && (!flag("ok") || flag("stopped")) { pauseMorning() }
            let use = m["usage"] as? [String: Any] ?? [:]
            var line: [String: Any] = ["event": "done", "turn": turn, "ok": flag("ok"), "ms": Int(Date().timeIntervalSince(turnStarted) * 1000)]
            if let path = m["sessionPath"] as? String, ["start", "resume", "reuse"].contains(path) {
                line["by"] = path
            }
            if let firstWords { line["first_ms"] = Int(firstWords.timeIntervalSince(turnStarted) * 1000) }
            for key in ["sdk_text_ms", "visible_ms"] { if let n = m[key] as? NSNumber { line[key] = n } }
            for key in ["input", "created", "cached", "output", "cost", "sdk_total"] { if let n = use[key] as? NSNumber { line[key] = n } }
            // The judge's group for this request (names and numbers only): which, how sure, how long it waited, whether given.
            if let state = m["judge"] as? String { judgeLast = (state == "ok", Date()) }     // for Settings: whether Jev answered when last asked
            if let group = m["group"] as? String { line["group"] = group; for key in ["sure", "waited", "judge_ms", "prefetch_ms", "given"] { if let n = m[key] as? NSNumber { line[key] = n } }; if let read = m["read"] as? String { line["read"] = read } }
            // Files attached to the request, and how many went inline: numbers only.
            for key in ["files", "inlined"] { if let n = m[key] as? NSNumber { line[key] = n } }
            if let quick = m["quick"] as? String { line["event"] = "quick"; line["kind"] = quick }     // the quick lane answered: its action's name
            if !use.isEmpty || m["quick"] is String { record(line) }
            if let carried = briefingTurn, (m["turn"] as? Int ?? turn) == carried { briefingTurn = nil }      // told or not (briefed), it is over
            dropEarlyFace()      // a reply with no stage line of its own: the first guess goes
            if ignoreDone { ignoreDone = false; listedNews = nil; return }
            if flag("ok") && !flag("stopped") && !silentReply {
                lastAnswered = Date()
            }
            defer { listedNews = nil }
            if eventTurn == nil && !silentReply { spokeSinceLook = true; spokeToUser(now: Date()) }      // a look follows the user's request
            if !busy && flag("stopped") { return }
            // A board note named in the answer ("by the way ...") counts as mentioned today.
            let said = text.lowercased()
            for card in boardCapability.cards() where card.state != "resolved" && card.title.count >= 4 && said.contains(card.title.lowercased()) { boardMemory.memory[card.id]?.mentioned = Date() }
            if flag("stopped") { speaker.stop() } else { speaker.flush() }
            if flag("ok"), !flag("stopped"), !silentReply, eventTurn == nil, !text.isEmpty,
               let told = m["told"] as? [Int] { finishNews(told, now: Date()) }
            if flag("stopped") { text += (text.isEmpty ? "" : "\n\n") + "(stopped)"; finish() }
            else if !flag("ok") {
                let slow = Date().timeIntervalSince(turnStarted) >= Notices.longTask
                fail(string("error")); keepIfSlow(slow)
            } else {
                if let name = pendingGame {          // asked through Claude: start now that the reply is over
                    pendingGame = nil; finish()
                    if name == "catch_me" { startChase() }
                    return
                }
                finishTextWork()
                if !text.isEmpty || card != nil { answeredAt = Date() }
                keepIfSlow(Date().timeIntervalSince(turnStarted) >= Notices.longTask)
                scheduleSimpleReply(now: Date())
                finish()
            }
        case "error":
            fail(string("message"))
        default:
            break
        }
    }

    // MARK: Tool labels

    // "mcp__mac__reminder_create" reads as "reminder create".
    static let listenTool = "mcp__mac__listen"
    static func label(_ tool: String) -> String {
        tool.hasPrefix("mcp__mac__") ? tool.dropFirst("mcp__mac__".count).replacingOccurrences(of: "_", with: " ") : tool
    }

    // Ends a spoken request after a pause, sends the assistant back to sleep after a quiet spell,
    // and restarts the transcriber now and then so its transcript stays small.
    func tick(now: Date = Date()) {
        watchSharing(now: now)
        if !inkRequests.isEmpty { settleInk(now: now) }
        if pointerCircles.contains(where: { now >= $0.until }) {
            let due = pointerCircles.filter { now >= $0.until }
            pointerCircles.removeAll { now >= $0.until }
            whiteboard.wipe(due.reduce(into: Set<Int>()) { $0.formUnion($1.ids) }, now: now)
        }
        nextPart()
        sendHeld(now: now)
        if let offer = morningOffer, offer.state != .asked, morningHeld != nil { tellMorningLate(now: now) }
        advanceMorning(now: now)
        advanceDaytime(now: now)
        // The quiet spell is counted from when she has finished working and talking.
        ears.stopWhisperIfIdle(now: now)
        // Asking Whisper about a sound with no words doesn't keep the conversation open: in a noisy
        // room that would hold the microphone open for ever.
        // A silent turn (the words were not for it) keeps nothing open: the television can't hold it awake.
        if awake && !silentReply && (busy || speaking || (transcribing && !ears.blind)) { awakeUntil = now.addingTimeInterval(followUp) }
        // The conversation said it is over: attending ends once the reply has been said, or a moment to read it if it wasn't.
        if endsConversation && !busy && !speaking { endsConversation = false; if awake { awakeUntil = speaker.muted || silentTurn ? now.addingTimeInterval(Self.readingTime) : .distantPast } }
        if awake && !ears.capturing && !transcribing && now > awakeUntil { sleep() }
        speaker.playback.expire(now)
        speaker.heal(now: now)
        if let at = spokeAt, !busy, !speaking, partsWaiting.isEmpty, now.timeIntervalSince(at) >= Self.afterSpeaking {
            spokeAt = nil
            dropSpokenAnswer()
        }
        expireSimpleReply(now: now)
        if let p = performance, now.timeIntervalSince(performedSince) >= p.duration { performance = nil }    // over: nothing more to look at
        if let later = sceneLater {      // the scene that had to wait: now, if it is free in time
            if now > later.until {
                if later.forUser { madeTold("could not show " + later.what.name + " before the wait expired", now: now) }
                sceneLater = nil
            }
            else if later.forUser ? movesForUser : mayMove, !listening, !ears.capturing, !transcribing, performance == nil { sceneLater = nil; book.played(later.what.name); record(["event": "performance", "kind": "written"]); perform(later.what, now: now) }
        }
        passTime(now: now)
        play(now: now)
        runChase(now: now)
        runTimers(now: now)
        ring(now: now)
        runCompanion(now: now)
        runWatches(now: now)
        runFollows(now: now)
        runWakeUps(now: now)
        notice(now: now)
        if !Self.underTest, engine == "cloud", online, !screensAsleep, bridge.running, let id = plan.poll(now) {
            send(["type": "plan_check", "id": id])
        }
        notify(now: now)
        watchBoard(now: now)
        watchScreenshots(now: now)
        watchSelection(now: now)
        if now.timeIntervalSince(powerLooked) > 30 {
            powerLooked = now
            let on = !Model.underTest && Power.saving(Power.read())
            if on != saving { saving = on }
        }
        if let trouble = micTrouble, now.timeIntervalSince(trouble) > Self.micRetry {
            micTrouble = nil; ears.forgiveFailures(); ears.refresh()
        }
        ears.checkHealth(now: now)
        ears.listen(now: now, pretending: testDeliver != nil)
    }
    func newChat() {
        endNonverbal()
        speaker.stop(); heldRequest = nil
        send(["type": "new"])
        forgetContext(); startedFresh = Self.clock() + ", by you"
        typing = false; attachments = []; typed = ""
        stopHiding(); endChase(); clip = nil; screenshot = nil
        clearAnswer(); modelName = ""
        finish()
    }
    func tidyMemory() {
        do { try connect(); memoryTidy = .working; send(["type": "memory_tidy"]) }
        catch { memoryTidy = .failed(Language.pick("Tidying didn't work. Please try again later.", "Не вдалося впорядкувати. Спробуйте пізніше.")) }
    }
    func saveTidiedMemory() {
        guard case .proposed(let before, let after) = memoryTidy else { return }
        memoryTidy = .working
        send(["type": "memory_tidy_save", "before": before, "after": after])
    }
    func deleteMemory(_ line: String) {
        memoryDeleteFailed = false
        do {
            try connect()
            send(["type": "memory_delete", "line": line])
        } catch {
            memoryDeleteFailed = true
        }
    }

    func use(_ newEngine: String) {
        guard newEngine != engine, !busy else { return }
        plan = PlanMonitor()
        engine = newEngine
        heldUnasked = []; lookDone = []; hidingNews = []; lookStranger = false
        lookAnswer = nil; lookFloor = aroundId + 1
        forgetContext(); startedFresh = Self.clock() + ", engine switch"
        UserDefaults.standard.set(newEngine, forKey: "engine")
        clearAnswer(); modelName = ""
        do {
            if bridge.running { send(["type": "engine", "engine": newEngine]) } else { try connect() }
        } catch { fail(error.localizedDescription) }
    }
    // Returns whether the click was taken.
    @discardableResult func decide(_ a: Approval, allow: Bool, session: Bool = false, choice: String? = nil) -> Bool {
        guard let pending = approvals.first(where: { $0.id == a.id }), pending.preview === a.preview else { return false }
        if allow && Date() < cardsWaitUntil { return false }          // just shown after a game: a stray click
        approvals.removeAll { $0.id == a.id }
        if let local = pending.localDecision {
            local(allow)
            releaseKeyboard?()
            return true
        }
        if a.preview != nil && !allow { pendingLook = nil }            // a look refused: its picture goes at once
        if a.tool == Self.label(Self.listenTool) && !allow { pendingSound = nil }      // and a listen's sound
        if allow && (a.preview != nil || a.tool == Self.label(Self.listenTool)) { lookCalledOff = false }      // an Esc for an earlier one doesn't stop this
        var reply: [String: Any] = ["type": "permission", "id": a.id, "allow": allow, "session": session]
        if allow, let choice, a.choices.contains(choice) { reply["choice"] = choice }
        send(reply)
        record(["event": "approval", "tool": a.tool, "allowed": allow])
        releaseKeyboard?()
        return true
    }
    func answer(_ q: Questions, _ answers: [String: String]?) {
        questions.removeAll { $0.id == q.id }
        var m: [String: Any] = ["type": "answer", "id": q.id]
        if let answers { m["answers"] = answers }
        send(m)
        releaseKeyboard?()
    }
    static func thousands(_ n: Int) -> String { n < 1000 ? "\(n)" : "\((n + 500) / 1000)k" }
    static func contextText(used: Int, max: Int, percent: Double) -> String {
        "\(Int(percent.rounded()))% used (\(thousands(used)) of \(thousands(max)) tokens)"
    }
    static func clock() -> String { Date().formatted(date: .omitted, time: .shortened) }
    func forgetContext() { recentScenes.removeAll(); recentTopic = nil; speaker.playback = PlaybackPosition(); contextUse = ""; summarised = ""; forgetRead() }
    func forgetRead() { privateTalk = false; readPage = false; screenSeen = false; soundHeard = false }
}
