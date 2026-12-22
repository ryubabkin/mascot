import Foundation

// The morning briefing: once a day, when the user's
// day starts (the first time at the Mac after their quiet hours or a long time away, at any hour), the conversation is
// woken with the day's facts, gathered by the app: stickers, meetings, reminders and birthdays (counts only), today's
// forecast and the user's own topics. Whether and how to offer it is the conversation's (the briefing skill). With nothing
// at all to tell, no wake-up (a border: there is nothing to brief).
// A topic of the morning briefing: the app's own (gathered by code) or the user's, a line of words for the
// conversation to look at with its tools ("open pull requests waiting for my review, through the GitHub connector").
// A topic with a connector is a number the app has counted through it before the briefing ("unread mail in the
// inbox", through Gmail): only the number reaches the conversation.
struct BriefingTopic: Codable, Equatable {
    var id: String; var name: String; var about = ""; var on = true; var connector: String? = nil
    var own: Bool { !Model.builtInTopics.contains { $0.id == id } }
}

// Each part owns its delivery IDs. A prepared part has no effect on the conversation.
struct MorningPart {
    let topic: String
    var text: String
    var sources: [[Int]] = []
    var covered: [Int] = []
    var numbers: [Int] = []
    var reference: TopicReference?
    var providerID: String?
    var slot = 0, slots = 0
    // A provider can retire prepared information while another topic is playing.
    var available: @MainActor () -> Bool = { true }
}

@MainActor extension Model {
    nonisolated static let builtInTopics: [(id: String, name: String)] = BriefingProvider.builtIns.map { ($0.id, $0.name) }
    static let ownTopicsKept = 8
    // The topics in the user's order. A built-in topic not stored yet comes on, at the end. The weather's switch is the
    // weather for its looks ("weatherLooks"), one consent for the city going to Open-Meteo.
    static var briefingTopics: [BriefingTopic] {
        get {
            var topics = (UserDefaults.standard.data(forKey: "briefingTopics")).flatMap { try? JSONDecoder().decode([BriefingTopic].self, from: $0) } ?? []
            // "This day" opens the morning, so it comes in first; another new one at the end.
            for b in builtInTopics where !topics.contains(where: { $0.id == b.id }) { b.id == "today" ? topics.insert(BriefingTopic(id: b.id, name: b.name), at: 0) : topics.append(BriefingTopic(id: b.id, name: b.name)) }
            if let w = topics.firstIndex(where: { $0.id == "weather" }) { topics[w].on = WeatherCapability.enabled }
            return topics
        }
        set {
            if let w = newValue.first(where: { $0.id == "weather" }) { WeatherCapability.enabled = w.on }
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "briefingTopics")
        }
    }
    // A topic dragged onto another in the Briefing tab takes its place; the ones between shift by one.
    static func movedTopic(_ topics: [BriefingTopic], id: String, to target: String) -> [BriefingTopic] {
        guard let from = topics.firstIndex(where: { $0.id == id }), let to = topics.firstIndex(where: { $0.id == target }), from != to else { return topics }
        var t = topics; let moving = t.remove(at: from); t.insert(moving, at: to); return t
    }
    // The user's words for a topic, on one line (they are told back at every briefing).
    static func topicWords(_ s: Any?, _ most: Int) -> String {
        String((s as? String ?? "").components(separatedBy: .controlCharacters).joined(separator: " ").split(separator: " ").joined(separator: " ").prefix(most))
    }
    // The assistant's briefing tool: list the topics, add one of the user's (a name and what to look at), or remove one.
    // The app's own topics are switched and ordered in Settings.
    func briefingTool(_ args: [String: Any]) -> (Bool, String) {
        var topics = Self.briefingTopics
        let name = Self.topicWords(args["name"], 40), about = Self.topicWords(args["about"], 200), via = Self.topicWords(args["connector"], 60)
        let found = topics.firstIndex { $0.name.lowercased() == name.lowercased() }
        switch args["action"] as? String ?? "" {
        case "resume", "skip", "end":
            let today = BoardMemory.dayKey(Date())
            guard preference("boardMorning", true) else { return (false, "Morning briefings are off.") }
            if morningOffer?.day == today && morningRunDay != today && boardMemory.morningDay != today {
                if args["action"] as? String == "end" {
                    morningQueue.removeAll(); morningHeld = nil; openingTopicCount = nil
                    completeMorning(today)
                    return (true, "Briefing cancelled for today.")
                }
                guard morningHeld?.day == today && !briefingGathering else {
                    return (false, "Still preparing. Say so. The app will ask before starting once ready.")
                }
                guard morningOffer?.state == .asked, args["action"] as? String == "resume" else {
                    return (false, "Wait for the app to offer the complete briefing and the user to accept.")
                }
                morningOffer = (today, .accepted)
                return (true, "The app will start the full briefing after this answer. No second confirmation or preview.")
            }
            guard !morningQueue.isEmpty, morningRunDay == today || boardMemory.morningDay == today else { return (false, "No remaining morning topics.") }
            if args["action"] as? String == "end" { morningQueue.removeAll() }
            if args["action"] as? String == "skip" {
                guard let index = morningQueue.firstIndex(where: { name.isEmpty || $0.topic.lowercased() == name.lowercased() }) else { return (false, "That topic is not waiting.") }
                let topic = morningQueue[index].topic
                morningQueue.removeAll { $0.topic == topic }
            }
            morningPaused = false
            if morningQueue.isEmpty && morningActive == nil { completeMorning(today) }
            return (true, morningQueue.isEmpty ? "Briefing ended." : "The app will speak the remaining topics after this answer. Do not repeat them.")
        case "list":
            return (true, "The morning briefing" + (preference("boardMorning", true) ? ", when the user's day starts" : ", switched off in Settings") + ":\n"
                    + topics.map { "- \($0.name)" + ($0.own ? ": \($0.about)" : "") + ($0.connector.map { " (counted through \($0))" } ?? "") + ($0.on ? "" : " (off)") }.joined(separator: "\n"))
        case "add":
            guard !name.isEmpty, !about.isEmpty else { return (false, "Give the topic a short name and say what to look at (and through which tool or connector).") }
            var counter: String?
            if !via.isEmpty {
                guard let c = Connectors.named(via, in: connectors) else { return (false, "No connector \(via) is there (or it is switched off in Settings → Claude → Connectors). The user adds one on claude.ai → Settings → Connectors; then add the topic again.") }
                counter = c.name
            }
            if let found {
                guard topics[found].own else { return (false, "\(topics[found].name) is one of the app's own topics: the user switches it in Settings.") }
                topics[found].about = about; topics[found].on = true; topics[found].connector = counter
            } else {
                guard topics.filter(\.own).count < Self.ownTopicsKept else { return (false, "The briefing has \(Self.ownTopicsKept) of the user's own topics already: one must go first.") }
                topics.append(BriefingTopic(id: "own-" + UUID().uuidString.prefix(8).lowercased(), name: name, about: about, connector: counter))
            }
            Self.briefingTopics = topics
            return (true, "Added to the morning briefing: \(name): \(about)" + (counter.map { ", counted through \($0) before each briefing; only the number reaches you." } ?? ".") + (preference("boardMorning", true) ? "" : " The morning briefing itself is switched off in Settings: it comes once the user switches it on."))
        case "remove":
            guard let found else { return (false, "No topic named \(name) in the briefing.") }
            guard topics[found].own else { return (false, "\(topics[found].name) is one of the app's own topics: the user switches it off in Settings.") }
            topics.remove(at: found); Self.briefingTopics = topics
            return (true, "Removed from the morning briefing: \(name).")
        default: return (false, "Unknown action.")
        }
    }
    // The user's day starts the first time they are at the Mac after the night ended: their quiet hours, or with none set
    // `defaultNight` (no fixed hour; opening the Mac at 8 or at 10 is the start). A border;
    // the conversation is told when the night ended and when they were last at the Mac, and judges the rest.
    static let defaultNight = (from: 0, to: 5)
    func noteDayStart(now: Date) {
        let today = BoardMemory.dayKey(now), last = boardMemory.lastPresent
        // A first run after an update that kept no presence yet: today is under way, not starting.
        if last == nil, !boardMemory.morningDay.isEmpty { boardMemory.lastPresent = now; return }
        if boardMemory.dayStarted != today, Self.dayStarts(after: last, now: now, quiet: Self.quietHours) {
            boardMemory.dayStarted = today; boardMemory.dayStartedAt = now; boardMemory.awaySince = last
        }
        if last.map({ now.timeIntervalSince($0) >= 300 }) ?? true { boardMemory.lastPresent = now }
    }
    static func dayStarts(after last: Date?, now: Date, quiet: (from: Int, to: Int)) -> Bool {
        guard let last else { return true }
        let night = quiet.from != quiet.to ? quiet : defaultNight
        guard !inQuietHours(now, from: night.from, to: night.to), let end = nightEnded(before: now, night: night) else { return false }
        return last < end
    }
    // The latest end of the night at or before a moment.
    static func nightEnded(before now: Date, night: (from: Int, to: Int)) -> Date? {
        let cal = Calendar.current
        guard let end = cal.date(bySettingHour: night.to, minute: 0, second: 0, of: now) else { return nil }
        return end > now ? cal.date(byAdding: .day, value: -1, to: end) : end
    }
    // When the day started, for the briefing: "the user's day started at 08:05 (the night ended at 05:00); last at the Mac
    // before that Tue 22:40".
    func dayWords() -> String {
        let q = Self.quietHours, night = q.from != q.to ? q : Self.defaultNight, f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE HH:mm"
        let started = boardMemory.dayStartedAt
        return "the user's day started" + (started.map { " at \(Self.hourMinute.string(from: $0))" } ?? "")
            + " (the night" + (q.from != q.to ? ", their quiet hours," : "") + " ended at \(String(format: "%02d:00", night.to)))"
            + (boardMemory.awaySince.map { "; last at the Mac before that \(f.string(from: $0))" } ?? "; the first time at the Mac")
    }
    // Called with the board's watch, every 20 seconds. Once the day has started and the user is at the Mac, its slow parts
    // are fetched (all fetched after their first words, it came a minute later); after those words it is
    // built from them and what is true then, and told.
    // Remember the key press even if gathering finishes during transcription.
    func markEarlyMorning(now: Date) {
        let day = BoardMemory.dayKey(now)
        guard engine == "cloud", preference("boardMorning", true), Self.briefingTopics.contains(where: \.on), boardMemory.morningDay != day,
              morningRunDay != day, morningOffer?.day != day,
              boardMemory.dayStarted == day || Self.dayStarts(after: boardMemory.lastPresent, now: now, quiet: Self.quietHours),
              briefingGathering || morningHeld?.day != day else { return }
        morningOffer = (day, .waiting)
    }

    private func completeMorning(_ day: String) {
        morningOffer = nil; morningRunDay = nil; morningPaused = false
        boardMemory.morningDay = day; saveBoardMemory()
    }

    private func openedMorning(_ day: String) {
        traceOpening(); morningHeld = nil; morningOffer = nil
        if morningQueue.isEmpty { completeMorning(day) }
        else { morningRunDay = day }
    }

    func watchMorning(now: Date, boardReady: Bool) {
        tellMorningLate(now: now)
        if let offer = morningOffer, offer.day == BoardMemory.dayKey(now), morningHeld?.day == offer.day { return }
        guard morningDue(now: now, boardReady: boardReady), !briefingGathering else { return }
        let today = BoardMemory.dayKey(now)
        if briefingEarly?.day != today {
            briefingGathering = true
            Task {
                briefingEarly = await briefingSlowParts(now: now)
                briefingFetched = (now, 1)
                await morningBriefing(now: now)
                briefingGathering = false
                tellMorningLate(now: now)
            }
        } else if briefingTurn == nil, morningHeld?.day != today || !spokeToday {
            // Gathered before the user's first words, and kept fresh until they come, so it can go with them.
            // What failed then (no network at login) is asked for again, and what has grown old is read afresh, only
            // before the user's first words: they never wait for it twice.
            let again = !spokeToday && briefingNeedsMore(now: now)
            briefingGathering = true
            Task {
                if again, let had = briefingEarly {
                    let old = now.timeIntervalSince(briefingFetched?.at ?? now) >= Self.briefingFreshFor
                    briefingFetched = (now, old ? 1 : (briefingFetched?.tries ?? 1) + 1)
                    briefingEarly = Self.merged(await briefingSlowParts(now: now), over: had, keep: !old)
                }
                await morningBriefing(now: now); briefingGathering = false; tellMorningLate(now: now)
            }
        }
    }
    nonisolated static let briefingRetry = 300.0, briefingTries = 4, briefingFreshFor = 7200.0
    func briefingNeedsMore(now: Date) -> Bool {
        guard let last = briefingFetched else { return false }
        let age = now.timeIntervalSince(last.at)
        if age >= Self.briefingFreshFor { return true }
        return age >= Self.briefingRetry && briefingMissing
    }
    // Something from outside the Mac could not be read yet, and it is still worth another try.
    var briefingMissing: Bool {
        guard let early = briefingEarly, let last = briefingFetched, last.tries < Self.briefingTries else { return false }
        return Self.briefingTopics.contains { t in
            guard t.on else { return false }
            if let via = t.connector { return Connectors.usable(via, in: connectors) != nil && early.counted[t.id]?.value == nil }
            return t.id == "today" && early.thisDay == nil || t.id == "weather" && WeatherCapability.background != nil && early.weather == nil
        }
    }
    // A second reading over the first. keep: the first is recent, so what the second couldn't get stays; else only the
    // day's own events, which don't change.
    static func merged(_ new: EarlyBriefing, over old: EarlyBriefing, keep: Bool) -> EarlyBriefing {
        guard new.day == old.day else { return new }
        let counted = keep ? old.counted.merging(new.counted) { $1.value == nil ? $0 : $1 } : new.counted
        let weather = new.weather == nil && keep ? (old.weather, old.scope) : (new.weather, new.scope)
        return (new.day, new.thisDay ?? old.thisDay, weather.0, weather.1, counted)
    }
    func morningDue(now: Date, boardReady: Bool) -> Bool {
        preference("boardMorning", true) && boardReady && morningRunDay != BoardMemory.dayKey(now) && boardMemory.morningDay != BoardMemory.dayKey(now)
            && boardMemory.dayStarted == BoardMemory.dayKey(now) && userPresent()
    }
    // The briefing opens the user's day. Until it is told (or found nothing to tell), it is still ahead,
    // and the looks' words wait no more for it (the old morning routine: a look greeting the user back with what waits).
    func briefingAhead(now: Date) -> Bool {
        // The user's day has started, or starts now (back after the night, before the board's watch has noted it).
        let today = BoardMemory.dayKey(now)
        // Waiting for consent must not silence unrelated daytime notifications.
        if morningOffer?.day == today && morningOffer?.state == .asked { return false }
        let dayOn = boardMemory.dayStarted == today
            || boardMemory.lastPresent.map { Self.dayStarts(after: $0, now: now, quiet: Self.quietHours) } ?? false
        if (morningRunDay == today || boardMemory.morningDay == today) && morningHeld == nil && !morningPaused && (!morningQueue.isEmpty || morningActive != nil) { return true }
        return engine == "cloud" && preference("boardMorning", true) && Self.briefingTopics.contains(where: \.on) && dayOn
            && (boardCapability.ready() || !Self.stickersToClaude) && morningRunDay != today && (boardMemory.morningDay != today || morningHeld?.day == today)
    }
    func briefingComing(now: Date) -> String? {
        let today = BoardMemory.dayKey(now)
        guard engine == "cloud", preference("boardMorning", true), boardMemory.morningDay != today,
              morningRunDay != today, briefingTurn == nil, !requestPrivate, !overheardNext else { return nil }
        if morningOffer?.day == today && morningOffer?.state == .asked {
            return "The app asked to start the full briefing. On consent call briefing resume. On cancellation use end. No preview."
        }
        guard briefingAhead(now: now) || morningOffer?.day == today else { return nil }
        if morningHeld?.day == today && !briefingGathering { return "Ready. Wait for the app to offer it. No preview." }
        return "Still preparing. If asked, say so. Never give a partial briefing. The app will ask when ready."
    }
    // The briefing to go with the user's request: gathered, not told, and nothing holding what is unasked (quiet hours, a
    // call, focus, a shared screen); never with words overheard.
    // Only with the user's own words on the cloud: not a button's action on a selection (its reply is the text alone), nor a
    // private request.
    func briefingWithRequest(canHold: Bool, now: Date) -> String? {
        settleBriefingTurn()
        guard engine == "cloud", preference("boardMorning", true), canHold, !requestPrivate, !briefingGathering, morningOffer?.day != BoardMemory.dayKey(now), let m = morningHeld, m.day == BoardMemory.dayKey(now), briefingTurn == nil, boardMemory.morningDay != m.day,
              !overheardNext, unaskedHold(now: now) == nil else { return nil }
        return m.text
    }
    // The helper gave it to the model with the request (briefed): told, as one told in its own turn is once sent. A request
    // the quick lane answered, or one that failed first, never gives it, and it is told in a turn of its own as before.
    func briefingSent(now: Date) {
        guard let m = morningHeld else { return }
        openedMorning(m.day)
        record(["event": "briefing", "kind": "told with the request"])
    }
    // A request that carried it and ended with no answer (an error, a newer request): it is the briefing's own turn's again.
    func settleBriefingTurn() { if let carried = briefingTurn, carried != turn || !busy { briefingTurn = nil } }
    private func traceOpening() {
        guard let count = openingTopicCount else { return }
        record(["event": "briefing topic", "slot": 1, "total": count, "outcome": "opening"])
        openingTopicCount = nil
    }
    func pauseMorning() {
        if let active = morningActive {
            tracePart(active.part, .interrupted)
            var retry = active.part
            retry.covered = []
            morningQueue.insert(retry, at: 0)
            morningActive = nil
        }
        if morningHeld == nil && !morningQueue.isEmpty { morningPaused = true }
    }

    // Never advance on generation alone. The same audio counters as daytime news detect failures.
    func advanceMorning(now: Date) {
        guard morningHeld == nil, !morningPaused, morningRunDay != nil || morningActive != nil || !morningQueue.isEmpty else { return }
        let today = BoardMemory.dayKey(now)
        guard morningRunDay == today || boardMemory.morningDay == today, preference("boardMorning", true) else {
            if let active = morningActive { tracePart(active.part, .expired) }
            for part in morningQueue { tracePart(part, .expired) }
            morningQueue.removeAll(); morningActive = nil; morningRunDay = nil; return
        }
        guard !busy, !speaking, eventTurn == nil, partsWaiting.isEmpty else { return }
        if let a = morningActive {
            let audio = speaker.audioProgress
            guard a.turn == turn, !text.isEmpty, !failed, !speaker.cutShort, audio.failed == a.audio.failed else { pauseMorning(); return }
            let spoken = audio.finished > a.audio.finished
            guard spoken || silentTurn || speaker.muted || !speaker.enabled else { pauseMorning(); return }
            if !spoken && unread { return }
            finishMorningPart(a.part, outcome: spoken ? .spoken : .acknowledged, now: now)
            morningActive = nil
        }
        if morningQueue.isEmpty { completeMorning(today); return }
        // Historical private reads keep their privacy protections, but never
        // deadlock playback. An active private request still holds the queue.
        guard eventsOpen, !buddyHidden, online, unaskedHold(now: now) == nil, !requestPrivate, !typing, !holding, userPresent() else { return }
        let enabled = Self.briefingTopics.filter(\.on)
        let waiting = Set(waitingFacts(now: now).map(\.n))
        while var part = morningQueue.first {
            // A follow-up during a pause may already have covered part of the snapshot.
            if !part.sources.isEmpty && !part.numbers.allSatisfy(waiting.contains) {
                let remaining = Set(part.numbers).intersection(waiting)
                guard !remaining.isEmpty else { tracePart(part, .skipped); morningQueue.removeFirst(); continue }
                let updated = newsPart(waitingFacts(now: now).filter { remaining.contains($0.n) }, topic: part.topic)
                part.text = updated.text
                part.numbers = updated.numbers
                part.sources = updated.sources
            }
            let active = enabled.contains { topic in part.providerID.map { $0 == topic.id } ?? (topic.name == part.topic) }
            guard part.available(), active, part.reference != .board || Self.stickersToClaude && !boardMemory.quiet(on: now),
                  part.numbers.allSatisfy(waiting.contains) else { tracePart(part, .skipped); morningQueue.removeFirst(); continue }
            let audio = speaker.audioProgress
            let context = "Morning briefing continuation. Tell this topic in your own voice. Choose what matters and how it connects. No greeting or other topics. For private counts use only the supplied numbers, never names or details. "
            guard happened("briefing", context + part.text) else { return }
            tracePart(part, .started)
            morningQueue.removeFirst()
            morningActive = (turn, part, audio)
            return
        }
        completeMorning(today)
    }

    func finishMorningPart(_ part: MorningPart, outcome: NewsOutcome, now: Date) {
        tracePart(part, outcome == .spoken ? .spoken : outcome == .acknowledged ? .acknowledged : .interrupted)
        guard outcome != .interrupted, part.available() else { return }
        let numbers = part.sources.isEmpty ? part.numbers : part.covered
        let delivered = recordDelivery(NewsDelivery(numbers: numbers, fromLook: false), outcome, now: now)
        if !part.sources.isEmpty {
            guard !delivered.isEmpty else { return }
            recentTopic = DeliveredTopic(at: now, reference: .news(delivered.map(\.n)), providerID: part.providerID ?? "news", deliveredIDs: delivered.map(\.n), available: part.available)
        } else if numbers.isEmpty || !delivered.isEmpty {
            if let id = part.providerID, [.unavailable, .timedOut].contains(preparation[id]) { return }
            recentTopic = DeliveredTopic(at: now, reference: part.reference ?? .topic(part.topic), providerID: part.providerID ?? "custom", deliveredIDs: delivered.map(\.n), available: part.available)
        }
        record(["event": "briefing", "kind": "part delivered", "count": delivered.count])
    }

    // The user's first words to it since their day started (opening the Mac and going for coffee is not a
    // moment to greet). The briefing is told only after them, as soon as it is ready.
    var spokeToday: Bool { boardMemory.dayStartedAt.map { started in recentRequests.contains { $0.at >= started } } ?? false }
    // Told as soon as the conversation is free: while the user is still talking to it, at the next free moment.
    func tellMorningLate(now: Date) {
        settleBriefingTurn()
        guard let m = morningHeld, m.day == BoardMemory.dayKey(now),
              spokeToday || (morningOffer?.day == m.day && !awake),
              preference("boardMorning", true), !briefingGathering, briefingTurn == nil,
              !requestPrivate, unaskedHold(now: now) == nil else { return }
        if let offer = morningOffer, offer.day == m.day {
            guard eventsOpen, online, !buddyHidden, !typing, !holding, userPresent(), partsWaiting.isEmpty else { return }
            switch offer.state {
            case .waiting:
                morningOffer = (m.day, .asked)
                let question = Language.pick("I'm ready with your morning briefing. Shall I start?",
                                             "Ранковий огляд готовий. Почати?")
                begin("", "")
                text = question
                speaker.say(question, reply: true, ukrainian: Language.isUkrainian)
                unread = speaker.muted || !speaker.enabled
                answeredAt = now; finish()
                record(["event": "briefing", "kind": "offered"])
                return
            case .asked: return
            case .accepted: break
            }
        }
        // Answered already today, it doesn't greet them again; said first, so no cut drops it.
        let answered = lastAnswered.map { a in boardMemory.dayStartedAt.map { a >= $0 } ?? false } ?? false
        if briefingTurn == nil, happened("briefing", (answered ? "You have already answered the user today: don't greet them again. " : "") + m.text) { openedMorning(m.day); record(["event": "briefing", "kind": "opening sent"]) }
    }
    func numberedParts(_ facts: [MorningPart]) -> [MorningPart] {
        facts.enumerated().map { index, fact in
            var part = fact
            part.slot = index + 1; part.slots = facts.count
            tracePart(part, .planned)
            return part
        }
    }
    func morningBriefing(now: Date) async {
        let today = BoardMemory.dayKey(now)
        let facts = await briefingFacts(now: now, early: briefingEarly?.day == today ? briefingEarly : nil)
        guard boardMemory.morningDay != today, morningRunDay != today, preference("boardMorning", true) else { return }
        // Nothing yet, but only because something could not be read: the day stays open for the next try.
        if facts.isEmpty, !spokeToday, briefingMissing { morningQueue.removeAll(); morningHeld = nil; return }
        if facts.isEmpty { morningQueue.removeAll(); morningHeld = nil; completeMorning(today); record(["event": "briefing", "kind": "nothing to tell"]); return }
        // Only a completed or explicitly dismissed run closes the day. A lost queue is gathered again.
        if morningHeld?.day != today { record(["event": "briefing", "kind": "gathered", "count": facts.count]) }
        morningPaused = false; morningActive = nil
        morningQueue = numberedParts(facts)
        openingTopicCount = facts[0].providerID == "today" ? facts.count : nil
        // The opening may accompany the user's greeting. Every subsequent topic has its own turn.
        let first = facts[0].providerID == "today" ? morningQueue.removeFirst().text : "Acknowledge the morning briefly. The app delivers all topics separately."
        morningHeld = (today, "The morning briefing (set in Settings), gathered at \(Self.hourMinute.string(from: now)): " + dayWords()
            + ". Use the briefing skill: in parts, a topic each. Only give this opening now. Never list tasks or stickers. " + first)
        tellMorningLate(now: now)
    }
    // The day's facts, a sentence each, in the user's order of topics; none for what is empty, switched off or not allowed.
    // The user's own topics are told as what to look at with its tools.
    // The parts that take long: what goes out (only the date to Wikipedia, the city to Open-Meteo) or through a connector.
    func briefingSlowParts(now: Date) async -> EarlyBriefing {
        let on = Set(Self.briefingTopics.filter(\.on).map(\.id))
        preparation = Dictionary(uniqueKeysWithValues: on.map { ($0, .preparing) })
        // Start independent reads together. Assemble topics below in settings order.
        let scope = WeatherCapability.background
        async let dayRead = dayFacts(now, enabled: on.contains("today"))
        async let weatherRead = weatherCapability.briefing(scope)

        var counted: [String: ConnectorCount] = [:]
        await withTaskGroup(of: (String, ConnectorCount?).self) { group in
            for topic in Self.briefingTopics where topic.on {
                guard let via = topic.connector, let key = Connectors.usable(via, in: connectors)?.key else { continue }
                let revision = connectorRevisions[key, default: 0]
                group.addTask { @MainActor in
                    let (count, timedOut) = await self.countThrough(via, topic.about)
                    return (topic.id, ConnectorCount(key:key, revision:revision, value:count, timedOut:timedOut))
                }
            }
            for await (id, n) in group { counted[id] = n }
        }
        return await (BoardMemory.dayKey(now), dayRead, weatherRead, scope, counted)
    }
    private func dayFacts(_ now: Date, enabled: Bool) async -> (days: [String], events: [String])? {
        guard enabled else { return nil }
        return await onThisDay?(now)
    }
    func briefingFacts(now: Date, early: EarlyBriefing? = nil) async -> [MorningPart] {
        let slow: EarlyBriefing
        if let early, early.day == BoardMemory.dayKey(now) { slow = early }
        else { slow = await briefingSlowParts(now: now) }
        var parts = [MorningPart]()
        let topics = Self.briefingTopics.filter(\.on)
        preparation = Dictionary(topics.map { ($0.id, Preparation.preparing) }, uniquingKeysWith: { first, _ in first })
        for topic in topics {
            let id = topic.id
            let allowed: @MainActor () -> Bool = { [weak self] in
                guard let self else { return false }
                switch id {
                case "meetings", "birthdays": return self.agendaAccess(.calendar)
                case "reminders": return self.agendaAccess(.reminders)
                case "stickers": return Self.stickersToClaude && self.boardCapability.ready()
                default: return true
                }
            }
            guard allowed() else { preparation[id] = .unavailable; continue }
            let contribution: [MorningPart]
            if let provider = briefingProviders[topic.id] {
                contribution = await provider.collect(self, topic, now, slow)
            } else if topic.own {
                contribution = [BriefingProvider.custom(self, topic, slow)]
            } else { preparation[id] = .unavailable; continue }
            guard allowed() else { preparation[id] = .unavailable; continue }
            var status: Preparation = contribution.isEmpty ? .empty : .ready
            if contribution.isEmpty && (id == "weather" || (id == "today" && slow.thisDay == nil)) { status = .unavailable }
            if let via = topic.connector {
                let snapshot = slow.counted[id]
                if let snapshot, snapshot.key == Connectors.usable(via, in: connectors)?.key,
                   connectorRevisions[snapshot.key, default: 0] == snapshot.revision {
                    status = snapshot.timedOut ? .timedOut : snapshot.value == nil ? .unavailable : snapshot.value == 0 ? .empty : .ready
                } else { status = .unavailable }
            }
            preparation[id] = status
            for var part in contribution {
                let current = part.available
                part.available = { [weak self] in
                    guard let self, allowed(), current(), topic.own || self.briefingProviders[id] != nil else { return false }
                    return Self.briefingTopics.contains { $0.id == id && $0.on && $0.connector == topic.connector }
                }
                part.providerID = topic.id
                parts.append(part)
            }
        }
        return parts
    }
    // Wikipedia's "on this day": the day's observances, international days among them, and chosen events
    // with their years, in the app's language; which, if any, is worth a word is the conversation's. Borders on how many
    // and how long, for the tokens: what would be read out is one or two.
    static let thisDayKept = (days: 20, events: 8, length: 160)
    static func thisDay(from json: [String: Any]) -> (days: [String], events: [String])? {
        func line(_ s: String) -> String { String(s.split(whereSeparator: \.isNewline).joined(separator: " ").prefix(thisDayKept.length)) }
        let days = ((json["holidays"] as? [[String: Any]]) ?? []).compactMap { $0["text"] as? String }.map(line).prefix(thisDayKept.days)
        let events = ((json["selected"] as? [[String: Any]]) ?? []).compactMap { e in (e["text"] as? String).map { t in ((e["year"] as? Int).map { "\($0): " } ?? "") + line(t) } }
        let kept = events.prefix(thisDayKept.events)
        return days.isEmpty && kept.isEmpty ? nil : (Array(days), Array(kept))
    }
    static func thisDayWords(_ day: (days: [String], events: [String]), now: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEEE, d MMMM yyyy"
        return "This day: \(f.string(from: now)). From Wikipedia's \"on this day\": observances: " + (day.days.isEmpty ? "none listed" : day.days.joined(separator: "; "))
            + (day.events.isEmpty ? "" : ". Events: " + day.events.joined(separator: "; ")) + "."
    }
    // A number counted through a connector by a small background session (bridge/follow.mjs), or nil; a border on the
    // wait, so the briefing isn't held by a session that hangs.
    nonisolated(unsafe) static var countLongest: TimeInterval = 180      // a test shortens it
    func countThrough(_ name: String, _ what: String) async -> (Int?, Bool) {
        guard let key = Connectors.usable(name, in: connectors)?.key else { return (nil, false) }      // switched off, gone, or not connected
        countId += 1; let id = countId
        record(["event": "service", "service": "counted through a connector"])
        send(["type": "count_through", "id": id, "connector": key, "others": connectors.map(\.key).filter { $0 != key }, "what": what])
        Task { try? await Task.sleep(for: .seconds(Self.countLongest)); counted(["id": id, "error": "late"]) }
        return await withCheckedContinuation { counting[id] = $0 }
    }
    func counted(_ m: [String: Any]) {
        guard let id = m["id"] as? Int, let waiting = counting.removeValue(forKey: id) else { return }
        let n = (m["count"] as? NSNumber)?.intValue
        record(["event": "service", "service": "counted through a connector", "ok": n != nil])
        waiting.resume(returning: (n.flatMap { $0 >= 0 ? $0 : nil }, m["error"] as? String == "late"))
    }
    // Today's forecast in words, from the hours left until 22:00: the lowest and highest temperature, and when it is wet.
    static func forecastWords(hours: [(hour: Int, temperature: Double, code: Int)], from now: Int) -> String? {
        let left = hours.filter { $0.hour >= now && $0.hour < 22 }
        guard let low = left.map(\.temperature).min(), let high = left.map(\.temperature).max() else { return nil }
        let wet = left.filter { ["drizzle", "rain", "snow", "thunderstorm"].contains(Weather.sky($0.code)) }
        let range = Int(low.rounded()) == Int(high.rounded()) ? "\(Int(low.rounded())) °C" : "\(Int(low.rounded())) to \(Int(high.rounded())) °C"
        guard !wet.isEmpty else { return range + ", dry" }
        var kinds: [String] = []
        for h in wet { let sky = Weather.sky(h.code); if !kinds.contains(sky) { kinds.append(sky) } }
        // Each wet stretch of hours on its own: rain at 09:00 and at 20:00 is not rain all day.
        var spans: [(from: Int, to: Int)] = []
        for h in wet.map(\.hour) { if let last = spans.last, last.to == h { spans[spans.count - 1].to = h + 1 } else { spans.append((h, h + 1)) } }
        return range + ", \(kinds.joined(separator: " and ")) " + spans.map { String(format: "from %02d:00 to %02d:00", $0.from, $0.to) }.joined(separator: " and ")
    }
}
