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
    let text: String
    var summary: String? = nil
    var numbers: [Int] = []
    var hint: String = ""
    var slot = 0, slots = 0
}

@MainActor extension Model {
    nonisolated static let builtInTopics: [(id: String, name: String)] = [("today", "This day"), ("stickers", "Stickers"), ("meetings", "Meetings"), ("reminders", "Reminders"), ("birthdays", "Birthdays"), ("weather", "Weather"), ("news", "Followed news")]
    static let ownTopicsKept = 8
    // The topics in the user's order. A built-in topic not stored yet comes on, at the end. The weather's switch is the
    // weather for its looks ("weatherLooks"), one consent for the city going to Open-Meteo.
    static var briefingTopics: [BriefingTopic] {
        get {
            var topics = (UserDefaults.standard.data(forKey: "briefingTopics")).flatMap { try? JSONDecoder().decode([BriefingTopic].self, from: $0) } ?? []
            // "This day" opens the morning, so it comes in first; another new one at the end.
            for b in builtInTopics where !topics.contains(where: { $0.id == b.id }) { b.id == "today" ? topics.insert(BriefingTopic(id: b.id, name: b.name), at: 0) : topics.append(BriefingTopic(id: b.id, name: b.name)) }
            if let w = topics.firstIndex(where: { $0.id == "weather" }) { topics[w].on = UserDefaults.standard.bool(forKey: "weatherLooks") }
            return topics
        }
        set {
            if let w = newValue.first(where: { $0.id == "weather" }) { UserDefaults.standard.set(w.on, forKey: "weatherLooks") }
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
                guard let c = Connectors.named(via, in: connectors) else { return (false, "No connector \(via) is there (or it is switched off in Settings → Connectors). The user adds one on claude.ai → Settings → Connectors; then add the topic again.") }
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
                await morningBriefing(now: now)
                briefingGathering = false
                tellMorningLate(now: now)
            }
        } else if briefingTurn == nil, morningHeld?.day != today || !spokeToday {
            // Gathered before the user's first words, and kept fresh until they come, so it can go with them.
            briefingGathering = true
            Task { await morningBriefing(now: now); briefingGathering = false; tellMorningLate(now: now) }
        }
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
            && (boardRead() || !Self.stickersToClaude) && morningRunDay != today && (boardMemory.morningDay != today || morningHeld?.day == today)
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
            morningQueue.insert(active.part, at: 0)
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
        let enabled = Set(Self.briefingTopics.filter(\.on).map(\.name))
        let waiting = Set(waitingFacts(now: now).map(\.n))
        while let part = morningQueue.first {
            guard enabled.contains(part.topic), part.topic != "Stickers" || Self.stickersToClaude && !boardMemory.quiet(on: now),
                  part.numbers.allSatisfy(waiting.contains) else { tracePart(part, .skipped); morningQueue.removeFirst(); continue }
            let audio = speaker.audioProgress
            if let words = part.summary {
                turn += 1; eventTurn = turn
                begin("", "", fresh: false)
                text = words; speaker.say(words, reply: true, ukrainian: Language.isUkrainian)
                unread = speaker.muted || !speaker.enabled
                answeredAt = now; finish()
            } else {
                guard happened("briefing", "Morning briefing continuation. Speak only this topic in one short part. No greeting, no other topics or task names. " + part.text) else { return }
            }
            tracePart(part, .started)
            morningActive = (turn, morningQueue.removeFirst(), audio)
            return
        }
        completeMorning(today)
    }

    func finishMorningPart(_ part: MorningPart, outcome: NewsOutcome, now: Date) {
        tracePart(part, outcome == .spoken ? .spoken : outcome == .acknowledged ? .acknowledged : .interrupted)
        guard outcome != .interrupted else { return }
        if !part.numbers.isEmpty {
            _ = recordDelivery(NewsDelivery(numbers: part.numbers, fromLook: false), outcome, now: now)
        }
        recentTopic = (now, part.hint.isEmpty ? part.topic : part.hint)
        record(["event": "briefing", "kind": "part delivered", "count": part.numbers.count])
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
        if facts.isEmpty { morningQueue.removeAll(); morningHeld = nil; completeMorning(today); record(["event": "briefing", "kind": "nothing to tell"]); return }
        // Only a completed or explicitly dismissed run closes the day. A lost queue is gathered again.
        if morningHeld?.day != today { record(["event": "briefing", "kind": "gathered", "count": facts.count]) }
        morningPaused = false; morningActive = nil
        morningQueue = numberedParts(facts)
        openingTopicCount = facts[0].topic == "This day" ? facts.count : nil
        // The opening may accompany the user's greeting. Every subsequent topic has its own turn.
        let first = facts[0].topic == "This day" ? morningQueue.removeFirst().text : "Acknowledge the morning briefly. The app delivers all topics separately."
        morningHeld = (today, "The morning briefing (set in Settings), gathered at \(Self.hourMinute.string(from: now)): " + dayWords()
            + ". Use the briefing skill: in parts, a topic each. Only give this opening now. Never list tasks or stickers. " + first)
        tellMorningLate(now: now)
    }
    // The day's facts, a sentence each, in the user's order of topics; none for what is empty, switched off or not allowed.
    // The user's own topics are told as what to look at with its tools.
    // The parts that take long: what goes out (only the date to Wikipedia, the city to Open-Meteo) or through a connector.
    func briefingSlowParts(now: Date) async -> (day: String, thisDay: (days: [String], events: [String])?, weather: String?, counted: [String: Int?]) {
        let on = Set(Self.briefingTopics.filter(\.on).map(\.id))
        // Start independent reads together. Assemble topics below in settings order.
        let city = UserDefaults.standard.string(forKey: "city") ?? ""
        async let dayRead = dayFacts(now, enabled: on.contains("today"))
        async let weatherRead = weatherFacts(city, enabled: on.contains("weather"))

        var counted: [String: Int?] = [:]
        await withTaskGroup(of: (String, Int?).self) { group in
            for topic in Self.briefingTopics where topic.on { if let via = topic.connector { group.addTask { @MainActor in (topic.id, await self.countThrough(via, topic.about)) } } }
            for await (id, n) in group { counted[id] = n }
        }
        return await (BoardMemory.dayKey(now), dayRead, weatherRead, counted)
    }
    private func dayFacts(_ now: Date, enabled: Bool) async -> (days: [String], events: [String])? {
        guard enabled else { return nil }
        return await onThisDay?(now)
    }
    private func weatherFacts(_ city: String, enabled: Bool) async -> String? {
        guard enabled, !city.isEmpty else { return nil }
        return await forecastNow?(city)
    }
    func briefingFacts(now: Date, early: (day: String, thisDay: (days: [String], events: [String])?, weather: String?, counted: [String: Int?])? = nil) async -> [MorningPart] {
        var facts: [MorningPart] = []
        let waiting = waitingFacts(now: now)
        let today = BoardMemory.dayKey(now), cal = Calendar.current
        let start = cal.startOfDay(for: now), end = cal.date(byAdding: .day, value: 1, to: start) ?? now
        let slow = early != nil ? early! : await briefingSlowParts(now: now), counted = slow.counted
        for topic in Self.briefingTopics where topic.on {
            func add(_ words: String, summary: String? = nil, items: [Fact] = [], hint: String = "") {
                facts.append(MorningPart(topic: topic.name, text: words, summary: summary, numbers: items.map(\.n), hint: hint))
            }
            switch topic.id {
            case "today":
                // Only the date goes to Wikipedia; without its list the date alone is not worth a wake-up.
                if let day = slow.thisDay {
                    add(Self.thisDayWords((day.days, []), now: now))
                    if !day.events.isEmpty { add("Events: " + day.events.joined(separator: "; ") + ". Choose one historical event and say how long ago.") }
                }
            case "stickers":
                guard Self.stickersToClaude, boardRead(), !boardMemory.quiet(on: now) else { continue }
                let cards = boardCards(), open = cards.filter { $0.state != "resolved" }
                if !open.isEmpty {
                    let overdue = open.filter { $0.outdated(today: today) }.count, due = open.filter { $0.due == today }.count
                    let active = open.filter { $0.state == "active" }.count, resolved = cards.count - open.count
                    let counts = Language.pick("Open stickers: \(open.count), including \(active) in progress. Overdue: \(overdue). Due today: \(due). Resolved: \(resolved).",
                                               "Відкритих стікерів: \(open.count), з них у роботі: \(active). Прострочено: \(overdue). На сьогодні: \(due). Завершено: \(resolved).")
                    let ids = Set(open.map(\.id))
                    add(counts, summary: counts, items: waiting.filter { $0.stickerId.map(ids.contains) == true }, hint: "open stickers. For details call board_list and filter to open stickers.")
                }
            case "meetings":
                guard let comingUp else { continue }
                let meetings = await comingUp(start, end).meetings.filter { $0.start > now }.sorted { $0.start < $1.start }
                if let first = meetings.first { add("Meetings today: \(meetings.count), the first at \(Self.hourMinute.string(from: first.start)).") }
            case "reminders":
                if let n = await remindersDue?(end), n > 0 { let words = Language.pick("Reminders due today or overdue: \(n).", "Нагадувань на сьогодні або прострочених: \(n).")
                    add(words, summary: words, hint: "due reminders. Read reminders for details.") }
            case "birthdays":
                if let n = birthdaysToday?(now), n > 0 { add("Birthdays today: \(n), in the calendar.") }
            case "weather":
                if let words = slow.weather { add("Weather today: \(words).") }
            case "news":
                // Summarise the exact snapshot by source. No external text becomes a prompt.
                let news = waiting.filter { ["feed", "topic", "task", "mail", "connector"].contains($0.category) }
                var used = Set<String>()
                for item in news {
                    let key = item.category + "|" + item.source
                    guard used.insert(key).inserted else { continue }
                    let group = news.filter { $0.category == item.category && $0.source == item.source }
                    let countOnly = ["task", "mail", "connector"].contains(item.category)
                    let source = String(item.source.prefix(80))
                    if countOnly {
                        let label = ["task": "завдання", "mail": "пошта"][item.category] ?? "сервіс"
                        let words = Language.pick("Updates (\(item.category)): \(group.count).", "Оновлення (\(label)): \(group.count).")
                        add(words, summary: words, items: group, hint: item.category + " updates. Check the relevant connector for details.")
                    } else {
                        // Keep every group addressable by one follows news lookup (at most ten IDs).
                        for i in stride(from: 0, to: group.count, by: 10) {
                            let chunk = Array(group.dropFirst(i).prefix(10))
                            let words = Language.pick("New updates from \(source): \(chunk.count).", "Нових оновлень від \(source): \(chunk.count).")
                            let ids = chunk.map { String($0.n) }.joined(separator: ", ")
                            add(words, summary: words, items: chunk, hint: "updates, IDs \(ids). For details use follows news.")
                        }
                    }
                }
            default:
                if let via = topic.connector {
                    let n = counted[topic.id] ?? nil
                    add(n.map { "\(topic.name): \($0) (\(topic.about), counted through \(via))." } ?? "\(topic.name): couldn't be counted through \(via) this morning.")
                } else { add("On the user's list, to look at with your tools: \(topic.name): \(topic.about).") }
            }
        }
        return facts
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
    func countThrough(_ name: String, _ what: String) async -> Int? {
        guard let key = Connectors.usable(name, in: connectors)?.key else { return nil }      // switched off, gone, or not connected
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
        waiting.resume(returning: n.flatMap { $0 >= 0 ? $0 : nil })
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
