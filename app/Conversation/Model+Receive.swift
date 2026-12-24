// What the helper sends (bridge/PROTOCOL.md), one message at a time. receive() checks whose turn it is and passes the
// message on; the longer ones have a function of their own below.
import SwiftUI

struct FromHelper {
    let fields: [String: Any]
    func string(_ key: String) -> String { fields[key] as? String ?? "" }
    func flag(_ key: String) -> Bool { fields[key] as? Bool ?? false }
    var id: Int { fields["id"] as? Int ?? 0 }
}

extension Model {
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
        let got = FromHelper(fields: m)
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
        case "compacted": gotCompacted(got)
        case "memory_deleted": gotMemoryDeleted(got)
        case "memory_tidied": gotMemoryTidied(got)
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
        case "retrying": gotRetrying(got)
        case "wake_judged":
            wakeJudged(id: m["id"] as? Int ?? -1, wake: flag("wake"))
        case "stage":
            if morningActive?.turn == turn, m["turn"] as? Int == turn, let ids = m["covered"] as? [Int] {
                morningActive?.part.markCoverage(ids)
            }
            if flag("cue") { receiveCue(face: string("face"), scene: string("scene")) }
            else { take(stage: m) }
        case "pen_ahead":      // the first point of a drawing still being written
            if busy, let x = m["x"] as? Double, let y = m["y"] as? Double, (0...1).contains(x), (0...1).contains(y), whiteboard.showing.isEmpty,
               let display = drawingScreen() { penAhead?(Whiteboard.standing(at: CGPoint(x: x, y: y), on: display)) }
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
        case "queue_group": gotQueueGroup(got)
        case "queue_lead": gotQueueLead(got)
        case "looked": gotLooked(got)
        case "lessons":
            if string("character") == sketchbook.character, !string("text").isEmpty { sketchbook.setLessons(string("text")) }
        case "tool": gotTool(got)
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
        case "question": gotQuestion(got)
        case "cancel":
            if windowReview == id { windowReview = nil }
            approvals.removeAll { $0.id == id }; questions.removeAll { $0.id == id }
            heldCards.removeAll { ($0["id"] as? Int) == id }
        case "briefed":
            if let carried = briefingTurn, (m["turn"] as? Int ?? -1) == carried { briefingSent(now: Date()) }
        case "done": gotDone(got)
        case "error":
            fail(string("message"))
        default:
            break
        }
    }

    private func gotCompacted(_ got: FromHelper) {
        let m = got.fields, string = got.string, flag = got.flag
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
    }

    private func gotMemoryDeleted(_ got: FromHelper) {
        let flag = got.flag
        memoryDeleteFailed = !flag("ok")
        if !memoryDeleteFailed {
            forgetContext()
            heldRequest = nil
            heldUnasked = []; lookDone = []; hidingNews = []; lookStranger = false
            lookAnswer = nil; lookFloor = aroundId + 1
            meetingsTold.subtract(meetingsUnsaid); meetingsUnsaid = []      // perhaps left unsaid for the note now gone: asked again
            if !busy { speaker.stop(); clearAnswer(); lastRequest = ""; lastFiles = [] }
            startedFresh = Self.clock() + ", memory deletion"
            memoryTidy = .idle
        }
        objectWillChange.send()
    }

    private func gotMemoryTidied(_ got: FromHelper) {
        let m = got.fields
        guard memoryTidy == .working else { return }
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
    }

    private func gotRetrying(_ got: FromHelper) {
        let m = got.fields
        // Claude Code retries for a long time. Two tries without any answer: offer the local model.
        if engine == "cloud" && busy && eventTurn == turn && (m["attempt"] as? Int ?? 0) >= 2 { send(["type": "stop", "turn": turn]); ignoreDone = true; text = ""; speaker.stop(); finish(); return }
        if engine == "cloud" && busy && (m["attempt"] as? Int ?? 0) >= 2 && (m["status"] as? Int ?? 0) == 0 {
            send(["type": "stop", "turn": turn]); ignoreDone = true
            finish()
            onHold("Claude isn't answering.", request: nil)
        }
    }

    private func gotQueueGroup(_ got: FromHelper) {
        let m = got.fields
        if shareHeadlines, let id = m["id"] as? Int, id == aroundId, id >= lookFloor,
           let numbers = m["numbers"] as? [Int], let anchor = numbers.first,
           newsPreviews[id] != nil, Set(numbers).count == numbers.count,
           let i = facts.firstIndex(where: { $0.n == anchor }) {
            let checked = m["checked"] as? [Int] ?? numbers
            let live = Set(facts.filter { $0.category == "feed" && $0.available(Date()) }.map(\.n))
            guard (2...8).contains(checked.count), checked.first == anchor,
                  Set(checked).count == checked.count, Set(numbers).isSubset(of: checked),
                  Set(checked).isSubset(of: live) else { return }
            let seen = Set(facts[i].comparedWith ?? []).intersection(live)
            let peers = Set(facts[i].storyMatches ?? []).intersection(live)
            facts[i].comparedWith = seen.union(checked.dropFirst()).sorted()
            facts[i].storyMatches = peers.union(numbers.dropFirst()).sorted()
            factsChanged()
        }
    }

    private func gotQueueLead(_ got: FromHelper) {
        let m = got.fields
        // A hint can only affect a future preview. It cannot authorize delivery.
        if let id = m["id"] as? Int, id == aroundId, id >= lookFloor,
           let n = m["number"] as? Int, newsPreviews[id] != nil,
           facts.contains(where: { $0.n == n && $0.available(Date()) }) {
            newsLead = (id,n)
        }
    }

    private func gotLooked(_ got: FromHelper) {
        let m = got.fields, string = got.string, flag = got.flag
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
        if !flag("none") { looksToday.add(kinds: m["kinds"] as? [String] ?? [], tokens: usage?["tokens"] as? Int ?? 0, words: !string("words").isEmpty, now: Date()) }
        // A finished Claude Code session it was told of: said by the app as before when the day's allowance can't pay a look.
        if flag("none"), string("reason") == "cap" || string("reason") == "local" { companionHeld.forEach(sayCompanion) }
        if !flag("none") || string("reason") == "cap" || string("reason") == "local" { companionHeld = [] }
        applyLook(m)
    }

    private func gotTool(_ got: FromHelper) {
        let string = got.string, flag = got.flag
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
    }

    private func gotQuestion(_ got: FromHelper) {
        let m = got.fields, string = got.string, flag = got.flag, id = got.id
        if slides != nil && (presenting || sharedHolds) && !flag("builder") {
            send(["type":"answer", "id":id]); return
        }
        if hiding != nil || hidingSoon || chase != nil { holdCard(m); return }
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
    }

    private func gotDone(_ got: FromHelper) {
        let m = got.fields, string = got.string, flag = got.flag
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
        if engine == "cloud", flag("ok"), !flag("stopped"), !use.isEmpty, !(m["quick"] is String) { lookHealth.answered() }     // its looks needn't wait out an earlier failure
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
    }
}
