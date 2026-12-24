// These cases exercise the actual model even when a window server is unavailable.
// Never inspect the user's display or create a visible overlay.
import AppKit
import Combine

extension SelfTests {
    static func preferences(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-preferences" else { return }
        let d = UserDefaults.standard
        d.setVolatileDomain(["speak": false], forName: UserDefaults.argumentDomain)
        let keys = ["character", "speechSpeeds", "speechSpeed", "wake", "dailyTokens", "callKey"]
        let saved = keys.map { ($0, d.object(forKey: $0)) }
        d.removeObject(forKey: "speechSpeeds"); d.set(1.1, forKey: "speechSpeed")
        d.set(true, forKey: "wake")
        d.set(500_000, forKey: "dailyTokens")
        d.set(CallKey.rightOption.rawValue, forKey: "callKey")
        let model = Model()
        model.testSend = { _ in }
        var wrong = 0
        func check(_ what: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", what)
            if !ok { wrong += 1 }
        }
        let live = Setup.userFolder.appendingPathComponent("mock-live")
        let scratch = testFolder(nil, live: live)
        check("standalone tests get fresh storage and reject the live folder", scratch != nil &&
              scratch != testFolder("", live: live) && testFolder(live.path, live: live) == nil &&
              testFolder(live.appendingPathComponent("characters").path, live: live) == nil &&
              testFolder(Setup.userFolder.path, live: live)?.path == Setup.userFolder.path)
        do {
            let root = Setup.userFolder.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            try Setup.prepareProfile(at: root)
            let files = ["Personal/Memory/notes.md", "Personal/Characters/custom", "Personal/Library/custom.md", "Personal/Library/custom.json"]
                .map { root.appendingPathComponent($0) }
            let original = Data("user content".utf8)
            for file in files { try original.write(to: file, options: .withoutOverwriting) }
            try Setup.prepareProfile(at: root)
            let attributes = try FileManager.default.attributesOfItem(atPath: root.path)
            check("a fresh personal folder is private and a relaunch preserves the user's files",
                  attributes[.posixPermissions] as? Int == 0o700 && files.allSatisfy { (try? Data(contentsOf: $0)) == original })
        } catch { check("prepare personal folder", false) }
        check("CORE-024 an unset voice speed inherits the existing preference", Speaker.speed(of: "octopus") == 1.1)
        Speaker.setSpeed(1.3, of: "octopus"); Speaker.setSpeed(0.9, of: "alpaca")
        for (id, speed) in [("octopus", 1.3), ("alpaca", 0.9), ("octopus", 1.3)] {
            d.set(id, forKey: "character")
            model.characterChanged()
            check("CORE-024 \(id) restores its own speaking speed", CharacterPack.chosen.id == id && Speaker.speed == speed)
            check("CORE-024 \(id) preserves global choices in both existing and new models",
                  CallKey.chosen == .rightOption && model.wakeEnabled && Model().wakeEnabled && Model.dailyTokens == 500_000)
        }
        model.engine = "cloud"
        var requests: [[String: Any]] = []
        model.testSend = { if $0["type"] as? String == "user" { requests.append($0) } }
        let originalTurn = model.turn
        model.askOnce("First question", notes: ["One approved line"], openedAt: originalTurn)
        check("TOOL-123 only reviewed lines accompany the current question", requests.count == 1 &&
              requests.first?["onceNotes"] as? [String] == ["One approved line"] && requests.first?["private"] as? Bool == true)
        model.finish()
        model.askOnce("Stale question", notes: ["One approved line"], openedAt: originalTurn)
        check("TOOL-123 previous consent expires on a new turn", requests.count == 1)
        model.askOnce("Another question", notes: [], openedAt: model.turn)
        check("TOOL-123 without history sends no entries", requests.count == 2 && requests.last?["onceNotes"] as? [String] == [])
        model.finish()
        model.engine = "local"
        model.heldUnasked = ["local held private fact"]
        model.lookDone = ["local look private fact"]
        model.hidingNews = ["local hiding private fact"]
        model.use("cloud")
        model.deliverRequest("An unrelated question", canHold: false)
        check("TOOL-123 engine switches drop pending local context from the outgoing request",
              requests.count == 3 && (requests.last?["held"] as? [String]) == []
                  && (requests.last?["looks"] as? [String]) == [])
        for (key, value) in saved { d.set(value, forKey: key) }
        print("failures:", wrong)
        exit(wrong == 0 ? 0 : 1)
    }

    static func attention(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-attention" else { return }
        UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "boardReminders": "on", "quietFrom": 0, "quietTo": 0], forName: UserDefaults.argumentDomain)
        var wrong = 0
        func check(_ name: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", name)
            if !ok { wrong += 1 }
        }
        let now = Date(), model = Model()
        var history = AttentionHistory()
        for _ in 0..<26 {
            history.offered(shown: false, sound: true, now: now)
            history.react(.stopped, now: now)
            history.react(.opened, now: now)
        }
        check("attention counts stops once in the same context and expires",
              history.summary(sound: true, now: now) == "recent offers with sound on, 24 spoken, 0 shown; the user manually stopped your speech 24 time(s)" &&
              history.summary(sound: false, now: now) == nil &&
              history.summary(sound: true, now: now.addingTimeInterval(21601)) == nil)
        check("only the next direct turn may clarify", history.request(turn: 7, eligible: true, now: now) &&
              !history.request(turn: 8, eligible: true, now: now))
        history.feedback("less", turn: 8, now: now)
        history.feedback("more", turn: 7, now: now)
        history.feedback("less", turn: 7, now: now)
        check("explicit feedback replaces one click", history.summary(sound: true, now: now)?.hasSuffix("stopped your speech 23 time(s), likely asked for more interruptions 1 time(s)") == true)
        history.offered(shown: true, sound: false, now: now)
        history.closed()
        history.react(.opened, now: now)
        check("private turn consumes the opportunity", !history.request(turn: 9, eligible: false, now: now) &&
              !history.request(turn: 10, eligible: true, now: now))
        history.feedback("less", turn: 9, now: now)
        check("automatic closing and private feedback are neutral", history.summary(sound: false, now: now) == nil)
        history.offered(shown: true, sound: false, now: now)
        history.react(.opened, now: now.addingTimeInterval(121))
        check("late action has no meaning", history.summary(sound: false, now: now) == nil)
        history.react(.opened, now: now)
        check("link interest is distinct", history.summary(sound: false, now: now)?.hasSuffix("opened a link 1 time(s)") == true)
        model.attention.offered(shown: false, sound: false, now: now)
        model.speaking = true
        model.clicked()
        model.speaking = false
        check("deliberate interruption reaches the look", model.aroundText(now: now).contains("stopped your speech 1"))
        _ = model.attention.request(turn: model.turn, eligible: true, now: now)
        let feedback: [String: Any] = ["type": "attention", "turn": model.turn, "choice": "less"]
        model.receive(feedback)
        check("judge hint reaches the look", model.aroundText(now: now).contains("likely asked for fewer interruptions 1"))
        model.attention = AttentionHistory()
        model.receive(feedback)
        check("reset discards pending feedback", model.attention.isEmpty && !model.aroundText(now: now).contains("attention:"))
        let fallback = Model()
        fallback.testSend = { _ in }
        fallback.attention.offered(shown: false, sound: false, now: now)
        fallback.attention.react(.stopped, now: now)
        let saved = UserDefaults.standard.stringArray(forKey: "paceWishes")
        fallback.paceWish("Fewer updates please", now: now)
        let state = fallback.aroundText(now: now)
        UserDefaults.standard.set(saved, forKey: "paceWishes")
        check("without a judge response the look still sees stops and explicit wishes",
              state.contains("stopped your speech 1") && state.contains("Fewer updates please"))
        var submitted = false
        fallback.testSend = { m in if m["type"] as? String == "user" { submitted = m["attention"] as? Bool == true } }
        fallback.deliverRequest("Fewer updates please", canHold: true)
        check("a recent offer enables the extra question on a direct request", submitted)
        exit(wrong == 0 ? 0 : 1)
    }

    static func newsQueue(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-news-queue" else { return }
        UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "boardReminders": "on", "quietFrom": 0, "quietTo": 0], forName: UserDefaults.argumentDomain)
        var wrong = 0
        func check(_ name: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", name)
            if !ok { wrong += 1 }
        }
        let now = Date(), model = Model()
        model.facts = [
            Fact(n: 1, category: "feed", source: "Test", text: "Waiting", added: now),
            Fact(n: 2, category: "task", source: "Test", text: "Later", added: now, told: now, revisitMinutes: 15),
            Fact(n: 3, category: "feed", source: "Test", text: "Done", added: now, told: now),
            Fact(n: 4, category: "feed", source: "Test", text: "Private item", added: now.addingTimeInterval(-180000), until: now.addingTimeInterval(-1))]
        let before = model.facts, s = model.newsSnapshot(now: now)
        let fixture = Model()
        fixture.facts = (1...5).map { Fact(n: $0, category: "task", source: "Task", text: "private", added: now) }
        fixture.facts += [Fact(n: 6, category: "feed", source: "Workshop", text: "Episode", added: now),
                          Fact(n: 7, category: "topic", source: "Topic", text: "Other", added: now)]
        let digest = fixture.followsTool(["action": "digest"])
        check("digest counts waiting news without content or acknowledgement", digest.0 && digest.1.contains("#6") && digest.1.contains("#7") &&
              !digest.1.contains("Episode") && !digest.1.contains("private") && fixture.listedNews == nil && !fixture.readPage)
        check("a stale or mixed selection cannot fall back to everything", !fixture.followsTool(["action": "news", "items": [6,1]]).0 &&
              !fixture.followsTool(["action": "news", "items": [99]]).0 && fixture.listedNews == nil)
        let detail = fixture.followsTool(["action": "news", "items": [6]])
        check("only the selected entry can count as heard", detail.0 && detail.1.contains("Episode") && !detail.1.contains("Other") &&
              !detail.1.contains("private") && fixture.facts.allSatisfy { $0.told == nil })
        let pages = Model()
        pages.facts = (1...24).map { Fact(n:$0,category:"feed",source:"Studio",text:"Episode \($0)",added:now) }
        let brief = pages.waitingText(now:now) ?? ""
        let page = pages.followsTool(["action":"news","page":2])
        check("group source appears once and coverage stays bounded", brief.components(separatedBy:"Studio").count == 2 && brief.contains("24 waiting") && !brief.contains("Episode 24"))
        check("details and authority page together",page.1.contains("#11 ") && !page.1.contains("#21 ") &&
              pages.listedNews?.waiting == Set(11...20) && pages.followsTool(["action":"digest","page":3]).1.contains("#24"))
        let mutedDefaults = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        UserDefaults.standard.setVolatileDomain(mutedDefaults.merging(["speak":true]) { _, new in new }, forName: UserDefaults.argumentDomain)
        let matching = Model()
        matching.facts = pages.facts
        matching.facts[1].category = "mail"; matching.facts[20].source = "Elsewhere"
        let meta = matching.facts.map { ["id":$0.n] as [String:Any] }
        let defaults = UserDefaults.standard
        let preferenceBefore = defaults.volatileDomain(forName:UserDefaults.argumentDomain)
        defaults.setVolatileDomain(preferenceBefore.merging(["judge":true,"judgeFeedTitles":false]) { _,v in v },forName:UserDefaults.argumentDomain)
        check("judge alone never opts into feed titles", matching.storyTitles(matching.facts,candidates:meta).isEmpty)
        defaults.setVolatileDomain(preferenceBefore.merging(["judge":true,"judgeFeedTitles":true]) { _,v in v },forName:UserDefaults.argumentDomain)
        matching.facts[5].source = "Another feed"
        let headlines = matching.storyTitles(matching.facts,candidates:meta)
        check("opted-in comparison includes only short feed titles and IDs", headlines.count == 8 &&
              !headlines.contains { $0["id"] as? Int == 2 || $0.keys.count != 2 })
        matching.aroundId = 1; matching.newsPreviews[1] = [1,2,3,4,5]
        matching.receive(["type":"queue_group","id":1,"numbers":[1,6]])
        check("grouping changes visibility only", matching.previewNews(matching.facts).contains { $0.n == 6 } &&
              matching.lookItems([1,6],id:1,now:now).isEmpty && matching.facts.allSatisfy { $0.told == nil })
        let next = matching.storyTitles(matching.facts,candidates:meta)
        let saved = try? JSONEncoder().encode(matching.facts)
        let reloaded = saved.flatMap { try? JSONDecoder().decode([Fact].self,from:$0) } ?? []
        check("stored digest skips compared pairs and forgets delivered peers",
              !next.contains { $0["id"] as? Int == 6 } &&
              NewsDigest(reloaded,useMatches:true).related == [[1,6]] &&
              NewsDigest(reloaded.filter { $0.n != 6 },useMatches:true).related.isEmpty &&
              NewsDigest(reloaded,useMatches:false).related.isEmpty)
        matching.sharedHolds = true
        check("sharing suppresses title comparisons",matching.storyTitles(matching.facts,candidates:meta).isEmpty)
        defaults.setVolatileDomain(preferenceBefore,forName:UserDefaults.argumentDomain)
        let session = Model()
        session.facts = pages.facts
        session.newsPreviews[1] = [1,2,3,4,5]
        func plan() {
            session.prepareDaytime([["tell":[2,3],"words":"A pair."],["tell":4,"words":"Last."]],first:[session.facts[0]],id:1,now:now)
            session.pendingNews = NewsDelivery(numbers:[1],fromLook:true,audio:AudioProgress())
        }
        plan()
        session.newsAudioEnded(AudioProgress(finished:1),stopped:false,now:now)
        session.text = "First."
        check("one response, separate receipts and no permission turn",session.nextDaytime(now:now) == nil &&
              session.nextDaytime(now:now.addingTimeInterval(1))?.items.map(\.n) == [2,3] && session.facts.filter { $0.told != nil }.count == 1)
        session.pendingNews = NewsDelivery(numbers:[2,3],fromLook:true,audio:AudioProgress())
        session.shaken(now:now.addingTimeInterval(2))
        check("a shake cancels prepared audio and preserves the interrupted topic",session.daytime.isEmpty && session.interruptedTopic?.ids == [2,3] && session.facts[1].available(now))
        session.shakeUntil = .distantPast
        session.prepareDaytime([["tell":2,"words":"Duplicate"]], first:[session.facts[1]],id:1,now:now)
        check("duplicate topics rejected",session.daytime.isEmpty)
        session.prepareDaytime([["tell":3,"words":"News"]], first:[session.facts[1]],id:1,now:now)
        session.daytimeReady = now; session.inCallNow = true
        check("a call between topics cancels the rest",session.nextDaytime(now:now) == nil && session.daytime.isEmpty && session.facts[2].told == nil)
        UserDefaults.standard.setVolatileDomain(mutedDefaults, forName: UserDefaults.argumentDomain)
        check("interrupted topic context has IDs only",session.status(now:now.addingTimeInterval(3))["interrupted inbox"]?.hasPrefix("IDs [2, 3].") == true)
        let controls = Model()
        controls.busy = true
        controls.usedPrivately("mcp__mac__follows")
        var result = false
        controls.testSend = { result = $0["ok"] as? Bool == true }
        let command: [String:Any] = ["name":"follows","args":["action":"postpone","minutes":30]]
        controls.appTool(command)
        check("a direct follow-up still controls timing after a private tool read", result && controls.inboxPausedUntil > now)
        controls.overheardTurn = true
        controls.appTool(command)
        check("overheard speech cannot alter timing", !result)
        let pause = pages.followsTool(["action":"postpone","items":[2,3],"minutes":30])
        check("group delay is distinct from delivery",pause.0 && !pages.facts[1].available(now) && pages.facts[1].told == nil && pages.facts[1].available(now.addingTimeInterval(1805)))
        check("resume and archive are independent", pages.followsTool(["action":"resume","items":[2]]).0 &&
              pages.facts[1].available(now) && pages.followsTool(["action":"archive","items":[3]]).0 && !pages.facts[2].available(now.addingTimeInterval(3600)))
        check("an action item cannot be silently archived", !fixture.followsTool(["action":"archive","items":[1,6]]).0 && fixture.facts[5].archivedAt == nil)
        fixture.sharedHolds = true
        check("screen sharing blocks both reads", !fixture.followsTool(["action": "digest"]).0 && !fixture.followsTool(["action": "news"]).0)
        let reaction = Model()
        reaction.actedOut("played a scene", now: now)
        reaction.touched("stroked", now: now.addingTimeInterval(2))
        reaction.touched("stroked", now: now.addingTimeInterval(3))
        check("positive feedback attaches once at gesture time", reaction.remarks.last?.after.count == 1)
        reaction.actedOut("another scene", now: now.addingTimeInterval(5))
        reaction.touched("stroked", now: now.addingTimeInterval(20))
        check("late play carries no evidence about a newer scene", reaction.remarks.last?.after.isEmpty == true)
        check("four distinct states and no acknowledgement on inspection", s.waiting.map(\.n) == [1] &&
              s.postponed.map(\.n) == [2] && s.delivered.map(\.n) == [3] && s.expired.map(\.n) == [4] &&
              model.facts == before && model.listedNews == nil && !model.readPage)
        model.pruneFacts(now: now)
        let later = model.newsSnapshot(now: now.addingTimeInterval(900))
        check("a reminder re-enters once at its deadline; expired history has no content",
              later.waiting.map(\.n) == [1,2] && later.postponed.isEmpty && later.expired.map(\.n) == [4] &&
              !String(describing: later.expired).contains("Private item"))
        model.presenting = true
        let hidden = model.newsSnapshot(now: now)
        check("capture redacts every queue section", hidden.waiting.isEmpty && hidden.postponed.isEmpty && hidden.delivered.isEmpty && hidden.expired.isEmpty)
        model.presenting = false
        let grouped = Model()
        grouped.testSend = { _ in }
        grouped.userPresent = { true }
        grouped.facts = [
            Fact(n: 1, category: "feed", source: "Workshop", text: "Part 1", link: "https://example.com/one", added: now),
            Fact(n: 2, category: "feed", source: "Workshop", text: "Part 2", link: "https://example.com/two", added: now),
            Fact(n: 3, category: "sticker due", source: "Board", text: "Call", added: now),
            Fact(n: 4, category: "topic", source: "Weather", text: "Rain", added: now)]
        grouped.watchAround(now: now)
        let id = grouped.aroundId
        grouped.facts.append(Fact(n: 5, category: "feed", source: "Workshop", text: "Late", added: now))
        check("a group is limited to visible news, never late arrivals or a bundled reminder",
              grouped.lookItems([2, 1], id: id, now: now).map(\.n) == [2, 1] &&
              grouped.lookItems([1, 5], id: id, now: now).isEmpty && grouped.lookItems([1, 3], id: id, now: now).isEmpty &&
              grouped.lookItems([1, 1], id: id, now: now).isEmpty && grouped.lookItems([1, 2], id: id + 1, now: now).isEmpty)
        check("queued speech honours the voice setting even when a look suggests a card",
              Model.newsDisplayReason(requested: true, enabled: true, hasItems: true) == nil &&
              Model.newsDisplayReason(requested: true, enabled: true, hasItems: false) == "chosen" &&
              Model.newsDisplayReason(requested: false, enabled: false, hasItems: true) == "speech off" &&
              Model.newsDisplayReason(requested: false, enabled: true, hasItems: true) == nil)
        // Related items of any kind go together, a sticker by itself; words for what waits that aren't said are never taken for told.
        do {
            let pairs = Model(); pairs.testSend = { _ in }; pairs.userPresent = { true }
            pairs.facts = [Fact(n: 1, category: "calendar", source: "Calendar", text: "Moved", added: now), Fact(n: 2, category: "calendar", source: "Calendar", text: "Added", added: now),
                           Fact(n: 3, category: "sticker due", source: "Board", text: "Call", added: now)]
            pairs.watchAround(now: now); let look = pairs.aroundId
            check("two calendar changes are one item to tell, a sticker goes by itself",
                  pairs.lookItems(2, id: look, now: now).map(\.text) == ["2 events added or changed"] && pairs.waitingFacts(now: now).count == 2 && pairs.lookItems([2, 3], id: look, now: now).isEmpty && pairs.lookItems(3, id: look, now: now).count == 1)
            let refused: [String: Any] = ["id": look, "words": "A move and a call.", "tell": [2, 3], "recheck": 120, "kinds": ["pace"]]
            pairs.applyLook(refused, now: now)
            check("words that couldn't be said count as nothing: it hears why, and is asked again in a minute, not at the time it chose for after",
                  pairs.pendingNews == nil && pairs.facts.allSatisfy { $0.told == nil } && String(describing: pairs.aroundState(now: now)).contains("were not said") && pairs.queueReviewAt == now.addingTimeInterval(60))
            pairs.reviewQueue(after: refused, now: now, acted: false)
            let usual = now.addingTimeInterval(min(30, max(1, Model.pace / 2)) * 60)
            check("refused again, it waits the usual while", pairs.queueReviewAt == usual && usual > now.addingTimeInterval(60))
            pairs.queueReviewAt = nil; pairs.reviewQueue(after: ["id": look, "words": "Two changes.", "tell": 2, "recheck": 120, "kinds": ["pace"]], now: now, acted: false)
            check("a good choice whose words something else held back doesn't wait out that time either", pairs.queueReviewAt == usual && pairs.tellsRefused == 0)
            pairs.applyLook(["id": look, "words": "Two changes in the calendar.", "tell": 2, "shown": true], now: now)
            let shown = pairs.pendingNews?.numbers == [2]; pairs.clicked()
            check("two calendar changes shown and clicked are both told, the sticker still waits",
                  shown && pairs.facts.filter { $0.told != nil }.map(\.n) == [1, 2])
        }
        let reply: [String: Any] = ["id": id, "words": "Two parts of a new tutorial.", "tell": [2, 1], "shown": true]
        let quiet = Model()
        quiet.shaken(now: now)
        check("shake pauses unsolicited delivery for exactly fifteen minutes", quiet.urgentGate(now: now).held != nil &&
              quiet.shakeUntil == now.addingTimeInterval(900))
        quiet.testSend = { _ in }
        quiet.waitingNotices = [Notice(id:"reminder|1",heading:"Reminder",title:"Test",detail:"")]
        quiet.notify(now:now.addingTimeInterval(899))
        quiet.remindOfCard(now:now)
        check("shake holds separate reminders and approval nudges", quiet.notices.isEmpty && quiet.waitingNotices.count == 1 && quiet.nudges == 0)
        quiet.notify(now:now.addingTimeInterval(900))
        check("queued reminder is eligible after pause",quiet.notices.first?.id == "reminder|1")
        quiet.activeMeetingEnd = { $0.addingTimeInterval(2400) }
        quiet.shaken(now: now)
        check("an active meeting extends the pause", quiet.shakeUntil == now.addingTimeInterval(2400))
        grouped.applyLook(reply, now: now)
        check("display alone is not a receipt; the first link is under the grouped message",
              grouped.pendingNews?.numbers == [2, 1] && grouped.link?.lastPathComponent == "two" && grouped.facts.allSatisfy { $0.told == nil })
        grouped.clicked()
        check("a grouped display records one neutral acknowledgement",
              grouped.attention.summary(sound: false, now: Date())?.contains("acknowledged a message 1") == true)
        check("one click acknowledges exactly the covered stories and keeps both sources",
              grouped.facts.filter { $0.delivery == .acknowledged && !$0.link.isEmpty }.map(\.n) == [1, 2] &&
              grouped.facts.dropFirst(2).allSatisfy { $0.told == nil } && grouped.lookItems([2, 1], id: id, now: now).isEmpty)
        grouped.pendingNews = NewsDelivery(numbers: [4, 5], fromLook: true, audio: AudioProgress())
        grouped.newsAudioEnded(AudioProgress(finished: 1, failed: 1), stopped: false, now: now)
        check("a failed audio piece leaves the whole summary available",
              grouped.facts.suffix(2).allSatisfy { $0.delivery == .interrupted && $0.available(now) })
        grouped.pendingNews = NewsDelivery(numbers: [4, 5], fromLook: true, audio: AudioProgress())
        grouped.screensAsleep = true; grouped.desktopAvailabilityChanged(now: now)
        grouped.newsAudioEnded(AudioProgress(finished: 1), stopped: false, now: now)
        check("a dark wake cannot acknowledge interrupted audio",
              grouped.unaskedHold(now: now) != nil && grouped.pendingNews == nil && grouped.facts.suffix(2).allSatisfy { $0.available(now) })
        grouped.screensAsleep = false; grouped.desktopAvailabilityChanged(now: now)
        grouped.pendingNews = NewsDelivery(numbers: [4, 5], fromLook: true, audio: AudioProgress())
        grouped.partsWaiting = ["The second item."]
        grouped.newsAudioEnded(AudioProgress(finished: 1), stopped: false, now: now)
        let stillPlaying = grouped.pendingNews != nil && grouped.facts.last?.told == nil
        grouped.partsWaiting = []
        grouped.newsAudioEnded(AudioProgress(finished: 2), stopped: false, now: now)
        check("a gap between parts cannot acknowledge the rest", stillPlaying && grouped.facts.suffix(2).allSatisfy { $0.delivery == .spoken })

        let r = Model()
        r.engine = "cloud"; r.online = true
        var sent = 0
        r.testSend = { if $0["type"] as? String == "around" { sent += 1 } }
        r.watchAround(now: now)
        let first = r.aroundId
        r.noteLookResult(["id": first, "none": true, "reason": "error", "error": "429 private"], now: now)
        r.noteLookResult(["id": first, "words": "late"], now: now)
        check("rate limit is a fixed label and a duplicate cannot reset it",
              r.lookHealth.resume == now.addingTimeInterval(300) && r.lookHealth.recent.first?.outcome == "rate limit" &&
              !String(describing: r.lookHealth).contains("private"))
        r.aroundPending = (0...50).map { AroundChange("own", "change \($0)") }
        r.watchAround(now: now.addingTimeInterval(299))
        check("no background call during the wait; pending changes bounded", sent == 1 && r.aroundPending.count == Model.pendingKept)
        r.watchAround(now: now.addingTimeInterval(300))
        check("the next eligible look combines waiting changes", sent == 2 && r.aroundPending.isEmpty)
        r.noteLookResult(["id": r.aroundId, "none": true, "reason": "error", "error": "rate limit"], now: now.addingTimeInterval(300))
        check("repeated failure doubles the wait", r.lookHealth.resume == now.addingTimeInterval(900))
        r.aroundPending = [AroundChange("heat", "warning")]
        r.watchAround(now: now.addingTimeInterval(301))
        check("a macOS warning can still reach a look", sent == 3)
        r.receive(["type": "looked", "id": r.aroundId, "words": ""])
        check("even a silent success clears backoff", r.lookHealth.resume == nil && r.lookHealth.failures == 0 && r.lookHealth.recent.first?.outcome == "silent")
        // An answer in the conversation shows Claude is there again: its looks don't wait out an earlier failure.
        do {
            let failed = { (reason: String) in r.aroundId += 1; r.noteLookResult(["id": r.aroundId, "none": true, "reason": "error", "error": reason], now: now) }
            failed("auth"); let trouble = r.lookHealth.trouble
            r.busy = true; r.receive(["type": "done", "turn": r.turn, "ok": false]); let afterFailure = r.lookHealth.resume != nil
            r.busy = true; r.receive(["type": "done", "turn": r.turn, "ok": true, "quick": "pause"]); let afterQuick = r.lookHealth.resume != nil
            r.busy = true; r.receive(["type": "done", "turn": r.turn, "ok": true]); let afterNote = r.lookHealth.resume != nil
            r.busy = true; r.receive(["type": "done", "turn": r.turn, "ok": true, "usage": ["input": 12]])
            check("an answer from Claude ends the pause after a failure; a failed one, a quick one or a note doesn't",
                  trouble == "auth" && afterFailure && afterQuick && afterNote && r.lookHealth.resume == nil && r.lookHealth.failures == 0 && r.lookHealth.trouble == nil)
            failed("no stage line"); r.busy = true; r.receive(["type": "done", "turn": r.turn, "ok": true, "usage": ["input": 12]])
            check("a failure of the look itself keeps its pause after an answer", r.lookHealth.resume != nil)
            failed("auth"); r.busy = false; let before = sent
            r.watchAround(now: now.addingTimeInterval(2)); let held = sent == before
            r.tryClaudeNow(); r.watchAround(now: now.addingTimeInterval(3))
            check("Try now looks again at once", held && sent == before + 1 && r.lookHealth.resume == nil)
        }
        // What Settings says about the next chance, and asking for what waits.
        do {
            let q = Model(); q.engine = "cloud"; q.online = true
            var asked: [String] = []; q.testSend = { if $0["type"] as? String == "user", let t = $0["text"] as? String { asked.append(t) } }
            q.queueDeliveredAt = now; q.queueReviewAt = nil
            let next = q.nextChance(now: now), later = q.nextChance(now: now.addingTimeInterval(Model.pace * 60 + 1))
            q.queueReviewAt = now.addingTimeInterval(60)
            check("the next chance is its pace from what it last told, or the review it chose; past it, only the moment is missing",
                  next == now.addingTimeInterval(Model.pace * 60) && later == nil && q.nextChance(now: now) == now.addingTimeInterval(60))
            q.typed = "a draft"; q.tellWaiting(); let draft = q.typed == "a draft"; q.typed = ""
            q.attachments = ["/tmp/a.txt"]; q.tellWaiting(); let file = q.attachments.count == 1; q.attachments = []
            q.online = false; q.tellWaiting(); q.online = true
            check("Tell me now waits for a draft, a file or a lost connection, and takes none of them", asked.isEmpty && draft && file && q.heldRequest == nil)
            q.tellWaiting(); check("Tell me now is a request of the user's", asked.count == 1 && q.busy)
            q.tellWaiting(); check("Tell me now adds nothing while it works", asked.count == 1)
        }
        var history = LookHealth()
        for i in 1...20 { history.receive(id: i, outcome: "error", failure: "network", now: now) }
        check("history and delay stay bounded", history.recent.count == 12 && history.resume == now.addingTimeInterval(1800))
        for (failure, delay) in [("auth", 900.0), ("network", 60), ("overloaded", 120), ("timeout", 60)] {
            var h = LookHealth()
            h.receive(id: 1, outcome: "error", failure: failure, now: now)
            check(failure + " initial delay", h.resume == now.addingTimeInterval(delay))
        }
        print("failures:", wrong)
        exit(wrong == 0 ? 0 : 1)
    }

    static func sharing(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-sharing" else { return }
        UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "quietFrom": 0,
            "quietTo": 0, "urgentAppear": true], forName: UserDefaults.argumentDomain)
        var wrong = 0
        func check(_ what: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", what)
            if !ok { wrong += 1 }
        }
        let model = Model(), start = Date()
        model.testSend = { _ in }
        var shared = false
        model.screenShared = { shared }
        model.screenAreas = { [CGRect(x: 0, y: 0, width: 1000, height: 800)] }
        model.watchSharing(now: start)
        check("CHAR-064 private desktop initially visible", !model.presenting && BoardWall.shown)
        // Its own picture (a look, a glance, a drawing's window check) is a watcher too, but not a shared screen.
        ScreenWatch.noteOwn(until: start + 1)
        shared = true
        model.watchSharing(now: start + 0.5)
        check("its own capture does not hide it", !model.presenting && !model.sharedHolds)
        shared = false
        model.watchSharing(now: start + 1.5)
        let mark = Mark(kind: .cross, points: [CGPoint(x: 0.2, y: 0.2)])
        model.whiteboard.add([mark], on: model.screenAreas()[0], front: nil)
        check("Visible marks make cleanup target the drawing", model.status(now: start)["drawing"] != nil)
        shared = true
        model.watchSharing(now: start + 2)
        check("CHAR-064 first detected capture hides Buddy, stickers and drawings",
              model.presenting && !BoardWall.shown && model.whiteboard.hidden)
        check("Hidden marks are retained without making cleanup target the drawing",
              !model.whiteboard.showing.isEmpty && model.status(now: start + 2)["drawing"] == nil)
        model.wake(now: start + 3)
        model.summon(now: start + 3)
        model.summonTyping(now: start + 3)
        check("CHAR-064 wake, summon and typing cannot reveal overlays", model.presenting)
        model.cancelTyping()
        model.watchSharing(now: start + 6)
        check("CHAR-064 sustained sharing hides Buddy and stickers",
              model.presenting && !BoardWall.shown && model.holdingAlerts)
        check("CHAR-064 sharing hides Buddy by default", model.hideBuddyWhileSharing && model.buddyHidden)
        defer { UserDefaults.standard.removeObject(forKey: "hideBuddyWhileSharing") }
        model.reduceMotion = { false }
        model.hideBuddyWhileSharing = false
        model.text = "Demo"
        check("CHAR-064 demo preference persists and allows direct replies and gestures",
              UserDefaults.standard.object(forKey: "hideBuddyWhileSharing") as? Bool == false &&
              !model.buddyHidden && model.showsCloud && model.movesForUser)
        check("CHAR-064 a demo holds alerts, autonomous motion, stickers and earlier drawings",
              model.presenting && model.holdingAlerts && !model.mayMove && !BoardWall.shown &&
              !model.whiteboard.hidden && model.whiteboard.showing.isEmpty)
        model.drawOnScreen([mark], on: model.screenAreas()[0], act: ("", nil))
        check("CHAR-064 new demo ink is visible and erasable without exposing private ink",
              model.whiteboard.showing.count == 1 && model.whiteboard.showing.first?.since != nil &&
              model.status(now: start + 6)["drawing"] != nil && model.whiteboard.marks.count == 2)
        model.hideBuddyWhileSharing = true
        check("CHAR-064 restoring privacy immediately hides an open reply", model.buddyHidden && !model.showsCloud && model.whiteboard.hidden)
        model.text = ""
        check("CHAR-066 no private display available for an urgent alert",
              model.urgentGate(now: start + 6).held != nil)
        model.awake = true
        model.watchSharing(now: start + 6.5)
        check("CHAR-064 a wake state cannot reveal Buddy on the only shared display",
              model.presenting && !BoardWall.shown)
        model.awake = false
        model.approvals = [Approval(id: 1, tool: "open_link", detail: "x", sessionRule: "", subagent: false, unsandboxed: false)]
        model.watchSharing(now: start + 7)
        check("CHAR-064 a pending approval stays private until a display is available",
              model.presenting && !BoardWall.shown && model.approvals.count == 1)
        model.approvals = []
        model.watchSharing(now: start + 7.5)
        check("CHAR-064 idle after interaction remains hidden", model.presenting && !BoardWall.shown)
        // An alert already in flight must also stay off the shared display.
        model.text = "Reminder"; model.urgent = true
        model.hideBuddyWhileSharing = false
        model.watchSharing(now: start + 8)
        check("CHAR-064 a second demo does not restore earlier demo marks", model.whiteboard.showing.isEmpty)
        check("CHAR-064 a demo hides an in-flight urgent message", !model.buddyHidden && !model.showsCloud)
        model.hideBuddyWhileSharing = true
        check("CHAR-064 CHAR-066 urgency cannot expose the shared desktop",
              model.presenting && !BoardWall.shown && model.unaskedHold(now: start + 8) != nil)
        shared = false
        model.watchSharing(now: start + 10)
        check("A brief gap in capture does not restore overlays", model.presenting)
        shared = true
        model.watchSharing(now: start + 11)
        shared = false
        model.watchSharing(now: start + 12)
        model.watchSharing(now: start + 14)
        check("CHAR-064 normal visibility returns after sharing",
              !model.presenting && BoardWall.shown && !model.whiteboard.hidden && model.urgentGate(now: start + 14).held == nil)
        model.clicked()
        check("CHAR-066 one click dismisses the private alert", !model.urgent && model.text.isEmpty)
        model.urgent = true; model.text = ""; model.finish()
        check("an empty result leaves no alert", !model.urgent)
        check("CHAR-064 private marks return after capture", model.whiteboard.showing.count == 2)
        model.inCallNow = true
        model.begin("test", "", direct: true)
        check("an ordinary call stays quiet", model.speaker.muted)
        model.presenting = true
        model.begin("test", "", direct: true)
        check("hidden sharing stays quiet", model.speaker.muted)
        model.hideBuddyWhileSharing = false
        model.begin("test", "")
        check("indirect speech stays quiet in demos", model.speaker.muted)
        model.quiet = false
        model.begin("test", "", direct: true)
        check("a direct voice question can be spoken in a demo call", !model.speaker.muted)
        model.quiet = true
        let settings = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        for enabled in [false, true] {
            UserDefaults.standard.setVolatileDomain(settings.merging(["speakTyped":enabled]) { _, new in new }, forName: UserDefaults.argumentDomain)
            model.typed = "test"; model.busy = false; model.sendTyped()
            check("demo respects typed speech preference", model.busy && model.speaker.muted == !enabled)
        }
        UserDefaults.standard.setVolatileDomain(settings, forName: UserDefaults.argumentDomain)
        model.hideBuddyWhileSharing = true
        check("restoring privacy mutes an ongoing demo", model.speaker.muted)
        model.presenting = false
        print("failures:", wrong)
        exit(wrong == 0 ? 0 : 1)
    }

    static func wardrobe(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-wardrobe" else { return }
        var failures = 0
        func check(_ name: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", name)
            if !ok { failures += 1 }
        }
        let m = Model(), day = Calendar.current.startOfDay(for: Date()).addingTimeInterval(3600)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: day)!
        let defaults = UserDefaults.standard
        defaults.setVolatileDomain(["holidayCalendars": "test", "speak": false, "weatherLooks": false], forName: UserDefaults.argumentDomain)
        var calendar: [String]? = [], writes = 0
        m.holidaysOn = { _, ids in ids.contains("test") ? calendar : [] }
        m.engine = "cloud"; m.testSend = { if $0["type"] as? String == "write_worn" { writes += 1 } }
        let proposal: [String: Any] = ["wear": ["hat"], "wearNew": "a cap", "kinds": ["weather"]]
        m.changeWear(proposal, requested: false, now: day)
        check("with the weather switched off nothing dresses it on an ordinary day", writes == 0 && m.outfit.things.isEmpty)
        do {    // Its own choice for the weather: put on, kept over a restart, taken off; nothing new is made, and the user's choice stands over it.
            let on: [String: Any] = ["holidayCalendars": "test", "speak": false, "weatherLooks": true]
            defaults.setVolatileDomain(on, forName: UserDefaults.argumentDomain)
            func own(_ wear: [String], new: String? = nil) { var a: [String: Any] = ["wear": wear, "kinds": ["weather"]]; a["wearNew"] = new; m.changeWear(a, requested: false, now: day) }
            own(["umbrella"]); let unknown = m.outfit.things
            m.weather = Weather(temperature: 8, sky: "rain", daytime: true)
            own(["umbrella"], new: "a yellow raincoat"); m.refreshWardrobe(now: day)
            check("its look takes the umbrella for the rain it was told, and has nothing new made", unknown.isEmpty && m.outfit.things == ["umbrella"] && m.wearSource == "weather" && writes == 0 && m.wornMaking == nil)
            m.refreshWardrobe(now: tomorrow); let overnight = m.outfit.things
            m.outfit = Outfit(); m.wearSource = ""; m.restoreWear(now: tomorrow)
            check("it keeps it over midnight and a restart", overnight == ["umbrella"] && m.outfit.things == ["umbrella"] && m.wearSource == "weather")
            own([]); let dry = m.outfit.things.isEmpty && m.wearSource.isEmpty
            own(["hat"]); check("it takes it off, and may dress again the same day", dry && m.outfit.things == ["hat"])
            let known = m.weather; m.weather = nil
            own(["umbrella"]); let blind = m.outfit.things; own([]); let bare = m.outfit.things
            check("with the weather unknown it puts nothing on, but can still take it off", blind == ["hat"] && bare.isEmpty)
            m.weather = known; own(["umbrella"])
            calendar = ["Test"]; m.refreshWardrobe(now: day, force: true); let festive = m.outfit.things
            calendar = []; m.refreshWardrobe(now: day, force: true)
            check("a holiday beginning or ending leaves what it wears for the weather", festive == ["umbrella"] && m.outfit.things == ["umbrella"])
            m.wornMaking = (77, "a scarf", day, "requested"); m.wornFor = CharacterPack.chosen.id
            m.wornMade(["id": 77, "name": "scarf"], now: day)
            check("a new thing the user asked for doesn't make the umbrella theirs too", m.outfit.things == ["scarf"] && m.wearSource == "requested")
            m.changeWear(["wear": ["sunglasses"]], requested: true, now: day); own(["umbrella"]); let kept = m.outfit.things
            m.changeWear(["wear": [String]()], requested: true, now: day); own(["umbrella"])
            check("the user's choice, also of nothing, stands over the weather", kept == ["sunglasses"] && m.outfit.things.isEmpty)
            m.wearSource = ""; own(["umbrella"])
            defaults.setVolatileDomain(["holidayCalendars": "test", "speak": false, "weatherLooks": false], forName: UserDefaults.argumentDomain)
            m.refreshWardrobe(now: day)
            let off = m.outfit.things.isEmpty && m.wearSource.isEmpty
            m.outfit = Outfit(things: ["umbrella"]); m.wearSource = "weather"; m.keepBody(); m.outfit = Outfit(); m.wearSource = ""; m.restoreWear(now: day)
            check("the weather switched off, what it wore for it comes off and isn't put back at a start", off && m.outfit.things.isEmpty)
            m.weather = nil
        }
        calendar = ["Test"]
        m.changeWear(["wear": ["hat"]], requested: false, now: day)
        check("verified holiday", m.outfit.things == ["hat"])
        defaults.setVolatileDomain(["holidayCalendars": "", "speak": false], forName: UserDefaults.argumentDomain)
        m.refreshWardrobe(now: day)
        check("deselecting a calendar removes its outfit", m.outfit.things.isEmpty)
        defaults.setVolatileDomain(["holidayCalendars": "test", "speak": false], forName: UserDefaults.argumentDomain)
        m.changeWear(["wear": ["hat"]], requested: false, now: day)
        calendar = nil
        m.refreshWardrobe(now: day + 61)
        m.changeWear(proposal, requested: false, now: day + 62)
        check("denied calendar clears stale holiday", m.holidays.names.isEmpty && m.outfit.things.isEmpty && writes == 0)
        calendar = ["Test"]
        let late = tomorrow - 3610
        m.changeWear(["wear": ["hat"]], requested: false, now: late)
        m.wornMaking = (123, "cap", late, m.wearSource); m.wornFor = CharacterPack.chosen.id
        m.wornMade(["id": 123, "name": "cap"], now: tomorrow - 3590)
        check("midnight retires holiday wear and rejects a late result even on consecutive holidays", m.outfit.things.isEmpty && m.wornMaking == nil)
        calendar = nil; m.busy = true; m.turn += 1; m.lastRequest = "put on your hat"
        let stage: [String: Any] = ["wearrequest": m.lastRequest, "wear": ["hat"]]
        m.eventTurn = m.turn; m.take(stage: stage, now: day); m.eventTurn = nil
        m.overheardTurn = true; m.take(stage: stage, now: day); m.overheardTurn = false
        m.take(stage: ["wearrequest": "unrelated", "wear": ["hat"]], now: day)
        check("events, overheard words and invented requests cannot authorize wear", m.outfit.things.isEmpty)
        m.take(stage: stage, now: day)
        m.outfit = Outfit(); m.wearSource = ""; m.restoreWear(now: tomorrow)
        calendar = ["Test"]; m.changeWear(["wear": ["umbrella"]], requested: false, now: tomorrow)
        check("explicit choice survives restart and wins over a holiday", m.outfit.things == ["hat"] && m.wearSource == "requested")
        m.lastRequest = "wear a crown"
        m.take(stage: ["wearrequest": m.lastRequest, "wearNew": "a crown"], now: tomorrow)
        let pending = m.wornMaking?.id ?? -1
        m.lastRequest = "take it off"
        m.take(stage: ["wearrequest": m.lastRequest, "wear": [String]()], now: tomorrow)
        m.wornMade(["id": pending, "name": "crown"], now: tomorrow + 1)
        m.changeWear(proposal, requested: false, now: tomorrow + 2)
        check("a user removal overrides pending work and today's holiday", pending > 0 && writes == 1 && m.outfit.things.isEmpty)
        exit(failures == 0 ? 0 : 1)
    }

    static func handTools(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-hand-tools" else { return }
        Task { @MainActor in
            var failures = 0
            func check(_ name: String, _ ok: Bool) {
                print(ok ? "PASS" : "FAIL", name)
                if !ok { failures += 1 }
            }
            let name = "test-tools-\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: name)!
            HandTool.pencil.stow("one", left: true, defaults: defaults)
            let reopened = UserDefaults(suiteName: name)!
            check("only the pencil has a pocket, scoped to the character",
                  HandTool.pencil.pocket("one", defaults: reopened) && !HandTool.hand.pocket("one", defaults: reopened) &&
                  !HandTool.pencil.pocket("two", defaults: reopened))
            defaults.removePersistentDomain(forName: name)
            let display = CGRect(x: -1000, y: -300, width: 1000, height: 800)
            let grip = CGPoint(x: 78, y: 69)
            var precise = true, samples = 0
            for left in [true, false] {
                for x in [-1000, -910, -520, -80, 0] {
                    for y in [-300, -240, 140, 470, 500] {
                        let target = CGRect(x: x - 8, y: y - 8, width: 16, height: 16)
                        guard let aim = HandTool.Aim(target: target, display: display, left: left) else { precise = false; continue }
                        let stance = aim.stance(for: grip)
                        let p = CGPoint(x: stance.x + (aim.mirrored ? -grip.x : grip.x), y: stance.y + grip.y)
                        let hit = target.intersection(display)
                        precise = precise && hypot(p.x - hit.midX, p.y - hit.midY) < 0.01 && display.contains(aim.at)
                        samples += 1
                    }
                }
            }
            check("the bare hand lands on the visible control across edges and mirrored displays", precise && samples == 50)
            check("an off-screen target is unreachable", HandTool.Aim(target: display.offsetBy(dx: 2000, dy: 0), display: display, left: false) == nil)
            let m = Model(), board = m.whiteboard
            m.testSend = { _ in }; m.reduceMotion = { false }; m.arrivedAt = .distantPast
            board.displays = { [(UInt32(1), display)] }
            board.spaceMap = { [1: 1] }
            let sample: [String: Any] = ["fps": 15, "seconds": 1,
                "frames": Array(repeating: [["r", 16.5, 3.5, 0.35, 0.35, "#404047", 1] as [Any]], count: 15)]
            let key = CharacterPack.chosen.id + "/penning"
            m.films[key] = Film(sample); m.filmFresh.insert(key)
            var invalid = sample
            invalid["frames"] = Array(repeating: [["r", 5, 5, 1, 1, "#404047", 1] as [Any]], count: 15)
            check("a legacy grip needs an actual point", Film(sample)?.contactTip != nil && Film(invalid)?.contactTip == nil)
            var detachable = sample
            let pixels: [[Any]] = [["r", 15.65, 2.3, 0.9, 0.9, "#cc7744", 1], ["r", 15.2, 1.4, 0.45, 0.45, "#f28c99", 1]] +
                Array(repeating: ["r", 15.45, 1.8, 0.45, 0.45, "#fac740", 1] as [Any], count: 4) +
                [["r", 16.5, 3.5, 0.35, 0.35, "#404047", 1]]
            detachable["frames"] = Array(repeating: pixels, count: 15)
            let socket = Film(detachable)?.pointingHand
            check("only the bare hand remains and unknown designs cannot report contact",
                  socket?.body.count == 1 && abs((socket?.point.x ?? 0) - 76.95) < 0.01 && Film(sample)?.pointingHand == nil &&
                  HandTool.hand.carried(left:false).isEmpty)
            var held = HeldTool(.hand, model: m)
            held.tip = CGPoint(x: -10, y: 22)
            let start = CGPoint(x: 50, y: 80)
            let stowed = held.contact(at: start)
            held.pose = socket?.body
            held.left = false
            let normal = held.contact(at: start)
            held.left = true
            check("only a visible grip has a contact point, reflected around the body",
                  stowed == nil && normal == CGPoint(x: 40, y: 102) && held.contact(at: start) == CGPoint(x: 60, y: 102))
            m.films[key] = Film(detachable)
            var feet = CGPoint(x: -400, y: 120), carried = false, reached = false, results: [Bool] = []
            let target = CGRect(x: -980, y: -295, width: 32, height: 32)
            let runner = Errands(model: m, anchor: { feet }, move: { p in
                feet = p
                if let tool = m.heldTool {
                    if tool.kind != .hand || (tool.pose?.count ?? 1) != 1 { carried = true }
                    if let t = tool.tip, tool.pose != nil {
                        let x = feet.x + (tool.left ? -t.x : t.x)
                        if hypot(x - target.midX, feet.y + t.y - target.midY) < 0.01 { reached = true }
                    }
                }
            })
            @MainActor func waitForIdle() async {
                let until = Date().addingTimeInterval(4)
                while !runner.idle && Date() < until { try? await Task.sleep(for: .milliseconds(16)) }
            }
            runner.point(target, display: display, seconds: 0.5, stillThere: { true }, done: { results.append($0 && reached) })
            await waitForIdle()
            check("walk empty-handed and make contact without ink", !carried && reached && results == [true] &&
                  runner.idle && m.heldTool == nil && board.isEmpty)
            reached = false
            runner.point(target, display: display, seconds: 1, stillThere: { false }, done: { results.append($0) })
            await waitForIdle()
            check("moved controls are never reported as pointed at", results == [true, false] && !reached && m.heldTool == nil)
            runner.point(target, display: display, seconds: 1, stillThere: { m.outfit.things = ["scarf"]; return true }, done: { results.append($0) })
            await waitForIdle()
            check("a changed costume invalidates the grip", results == [true, false, false] && !reached && m.heldTool == nil)
            m.outfit = Outfit()
            runner.point(target, display: display, seconds: 1, stillThere: { m.desktopChanged(); return true }, done: { results.append($0) })
            await waitForIdle()
            check("a Space change cancels the old contact", results == [true, false, false, false] && !reached && m.heldTool == nil)
            runner.point(target, display: display, seconds: 1, stillThere: { true }, done: { results.append($0) })
            try? await Task.sleep(for: .milliseconds(30))
            runner.stop()
            await waitForIdle()
            check("stop replies once and releases the gesture", results.count == 5 && results.last == false && m.heldTool == nil)
            // Two independent strokes. Stop partway through the first and inspect the actual grip.
            let line = Mark(kind: .line, points: [CGPoint(x: 0.1, y: 0.4), CGPoint(x: 0.8, y: 0.4)])
            board.add([line, Mark(kind: .label, points: [CGPoint(x: 0.3, y: 0.6)], text: "Test")], on: display, front: nil)
            let ids = Set(board.marks.map(\.id))
            for id in ids { board.begin(id: id) }
            board.finishTracing(ids)
            m.wipeMarks = { runner.wipe(at: $0, scene: $1, seconds: $2, arrived: $3) }
            var samplesWiped = 0, error = 0.0, previous = 1.0
            let measure = board.$marks.sink { marks in
                guard let first = marks.first, first.mark == line, let p = first.progress, p < previous, p > 0 else { return }
                previous = p
                guard let tool = m.heldTool, tool.kind == .hand, tool.pose?.count == 1, let grip = tool.tip else { error = .infinity; return }
                let ink = line.contact(in: display.size, progress: p)
                error = max(error, hypot(feet.x + (tool.left ? -grip.x : grip.x) - display.minX - ink.x,
                                         feet.y + grip.y - display.maxY + ink.y))
                samplesWiped += 1
            }
            _ = m.wipeScreen(act: ("none", 0))
            let limit = Date() + 3
            while previous > 0.65 && Date() < limit { try? await Task.sleep(for: .milliseconds(10)) }
            runner.stop()
            await waitForIdle()
            let remaining = previous
            try? await Task.sleep(for: .milliseconds(100))
            check("hand erases from the tip and Stop preserves untouched ink",
                  samplesWiped > 3 && error < 0.01 && remaining > 0 && remaining < 0.8 && board.showing.count == 2
                  && board.marks.first?.progress == remaining && board.marks.last?.progress == 1 && m.heldTool == nil)
            _ = m.wipeScreen(act: ("none", 0))
            await waitForIdle()
            measure.cancel()
            check("a new wipe resumes at the remaining endpoint and releases the hand", board.showing.isEmpty && error < 0.01 && m.heldTool == nil)
            // A character whose pencil can't be taken out of its hand erases along the strokes all the same, with the pencil.
            board.clear(); m.films[key] = Film(sample)
            board.add([line], on: display, front: nil)
            let drawn = board.marks[0].id
            board.begin(id: drawn); board.finishTracing([drawn])
            var lengths = [Double]()
            let shrinking = board.$marks.sink { marks in
                if let first = marks.first, first.gone == nil, let p = first.progress, p < 1, p > 0, m.heldTool?.pose != nil { lengths.append(p) }
            }
            _ = m.wipeScreen(act: ("none", 0))
            await waitForIdle()
            shrinking.cancel()
            check("any pencil erases line by line, never the whole drawing at once",
                  lengths.count > 3 && lengths == lengths.sorted(by: >) && board.showing.isEmpty && m.heldTool == nil)
            m.films[key] = Film(detachable)
            m.wipeMarks = nil
            board.clear()
            m.drawMarks = { runner.draw($0, replacing: $1, scene: $2, seconds: $3, begin: $4) }
            board.add([line], on: display, front: nil)
            let original = board.marks[0].id
            board.begin(id: original)
            board.finishTracing([original])
            let replacement = Mark(kind: .line, points: [CGPoint(x: 0.25, y: 0.7), CGPoint(x: 0.65, y: 0.7)])
            m.drawOnScreen([replacement], on: display, act: ("none", 0), wiping: [original])
            let until = Date() + 3
            while board.marks.first?.progress == 1 && Date() < until { try? await Task.sleep(for: .milliseconds(10)) }
            let stayed = board.marks.first?.id == original && board.marks.first?.gone == nil && board.marks.last?.since == nil
            runner.stop()
            await waitForIdle()
            check("a cancelled replacement keeps the untouched segment and drops new ink",
                  stayed && board.marks.count == 1 && board.marks.first?.id == original && (board.marks.first?.progress ?? 1) < 1)
            m.drawOnScreen([replacement], on: display, act: ("none", 0), wiping: [original])
            await waitForIdle()
            check("replacement takes the pencil only after the hand has cleared the original",
                  board.showing.count == 1 && board.showing.first?.mark == replacement && board.showing.first?.progress == 1)
            board.clear()
            exit(failures == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }

    static func rehearsal(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-rehearsal" else { return }
        Task { @MainActor in
            var failures = 0
            func check(_ name: String, _ ok: Bool) {
                print(ok ? "PASS" : "FAIL", name)
                if !ok { failures += 1 }
            }
            let display = CGRect(x: -1000, y: 0, width: 1000, height: 800)
            let second = CGRect(x: 0, y: 500, width: 800, height: 900)
            let start = CGPoint(x: -300, y: 100), end = CGPoint(x: 600, y: 1000)
            let route = Errands.route(from: start, to: end, screens: [display, second])
            check("offset screens use a reachable crossing", route == [CGPoint(x: 0, y: 650), end])
            check("no carrying across a display gap", Errands.route(from: start, to: end, screens: [display, second.offsetBy(dx: 20, dy: 0)]) == nil)
            let m = Model(), board = m.whiteboard
            m.testSend = { _ in }; m.reduceMotion = { false }; m.arrivedAt = .distantPast
            board.displays = { [(UInt32(1), display), (UInt32(2), second)] }
            var space: UInt64 = 1, beside: UInt64 = 2
            board.spaceMap = { [1: space, 2: beside] }
            let line = Mark(kind: .line, points: [CGPoint(x: 0.02, y: 0.35), CGPoint(x: 0.62, y: 0.5)])
            let tip = CGPoint(x: 76, y: 70)
            board.add([line], on: display, front: nil)
            let id = board.marks[0].id
            guard let first = board.stroke(id, tip: tip) else { print("FAIL missing route"); exit(1) }
            let edge = first.pose(0, mirrored: false)
            check("left edge turns the pencil, keeping exact contact", edge.mirrored && abs(edge.at.x - tip.x + 980) < 0.01)
            if let opposite = board.stroke(id, tip: CGPoint(x: -76, y: 70)) {
                let start = opposite.pose(0, mirrored: false), end = opposite.pose(1, mirrored: false)
                check("a screen-left grip preserves left-to-right ink and contact",
                      !start.mirrored && !end.mirrored && start.at == edge.at && abs(end.at.x - start.at.x - 600) < 0.01)
            } else { check("screen-left pencil supported", false) }
            check("ink cannot advance if the pencil misses", !board.advance(first, to: 0.5, at: .zero, mirrored: false) && board.marks[0].progress == nil)
            let label = Mark(kind: .label, points: [CGPoint(x: 0.95, y: 0.5)], text: "Вітаю, Buddy")
            let box = label.labelBox(in: display.size)
            check("text reveal uses the fixed final layout", box.maxX <= 1000 && abs(label.contact(in: display.size, progress: 0.5).x - box.midX) < 0.01)
            let bad = Mark(kind: .circle, points: [CGPoint(x: 0, y: 0.2)])
            board.add([bad], on: display, front: nil)
            check("a circle crossing an edge is caught before first ink", board.stroke(board.marks[1].id, tip: tip) == nil)
            board.clear()
            let raw: [String: Any] = ["fps": 15, "seconds": 1, "penTip": [16.0, 4.0],
                "frames": Array(repeating: [["r", 16, 4, 1, 1, "#222222", 1] as [Any]], count: 15)]
            let key = CharacterPack.chosen.id + "/penning"
            let grip = [["r",15.75,3.75,0.5,0.5,"#222222",1] as [Any]]
            var resting = raw
            resting["frames"] = Array(repeating: grip, count: 15)
            m.films[key] = Film(resting); m.filmFresh.insert(key)
            var moving = raw
            moving["frames"] = (0..<15).map { i in [["r", i % 4, 7, 1, 1, "#884400", 1] as [Any]] + grip }
            m.films[key + " stride=1"] = Film(moving); m.filmFresh.insert(key + " stride=1")
            var gait = DrawingSteps()
            let a = CGPoint(x: 100, y: 0), b = CGPoint(x: 90, y: 0), c = CGPoint(x: 0, y: 0)
            let left = gait.advance(from: a, to: b, mirrored: false)
            let raised = gait.advance(from: b, to: c, mirrored: false)
            let still = gait.advance(from: c, to: c, mirrored: false)
            let mirrored = gait.advance(from: c, to: b, mirrored: true)
            let right = gait.advance(from: b, to: a, mirrored: false)
            check("drawing looks along motion, steps by distance and compensates for a mirrored grip",
                  left == 0 && raised == 1 && still == raised && mirrored < 2 && right >= 2)
            check("mismatched pencil positions cannot replace a measured pose",
                  DrawingSteps.poses(Film(moving), grip: Film(raw)!, erasing: false) == nil)
            var feet = CGPoint(x: -900, y: 450), worst = 0.0, samples = 0
            var steps = Set<Int>()
            let runner = Errands(model: m, anchor: { feet }, move: { feet = $0 })
            var measured = 0.0
            let contact = board.$marks.sink { current in
                let point = feet
                guard m.errandMood == .penning, m.heldTool?.kind == .pencil, let mark = current.first, let p = mark.progress, p > measured, p < 1 else { return }
                measured = p
                if let frame = m.tracingPose, frame.count == 2 { steps.insert(Int(frame[0].box.minX)) }
                let ink = mark.mark.contact(in: display.size, progress: p)
                worst = max(worst, hypot(point.x + (m.tracingMirrored ? -72 : 72) - display.minX - ink.x, point.y + 66 - display.maxY + ink.y))
                samples += 1
            }
            defer { contact.cancel() }
            m.drawMarks = { runner.draw($0, replacing: $1, scene: $2, seconds: $3, begin: $4) }
            var bounds = CGRect(x: 20, y: 20, width: 700, height: 500)
            board.geometry = { _ in Whiteboard.Geometry(owner: 7, bounds: bounds) }
            m.drawOnScreen([line], on: display, act: ("none", 0)); board.follow(42)
            let deadline = Date() + 5
            while (board.marks.first?.progress ?? 0) < 0.2 && Date() < deadline { try? await Task.sleep(for: .milliseconds(10)) }
            let frozen = board.marks.first?.progress ?? 0
            bounds.origin.x += 300; board.checkWindow()
            try? await Task.sleep(for: .milliseconds(70))
            check("moving a window freezes ink during the new approach", frozen > 0 && frozen < 1 && board.marks.first?.progress == frozen)
            while !runner.idle && Date() < deadline { try? await Task.sleep(for: .milliseconds(16)) }
            check("actual tracing alternates its feet while travelling right", steps.contains(2) && steps.contains(3))
            check("rehearsed contact stays exact through release", worst < 0.01 && samples > 10 && board.marks.first?.progress == 1 && m.tracingPose == nil && m.heldTool == nil)
            // The user's case: it draws on one screen while they switch desktops on the other.
            m.bodyDisplays = { runner.displaysInUse }; m.spacesSeen = board.spaceMap()
            board.clear(); m.drawOnScreen([line], on: display, act: ("none", 0))
            let begun = Date() + 5
            while (board.marks.first?.progress ?? 0) < 0.2 && Date() < begun { try? await Task.sleep(for: .milliseconds(10)) }
            let half = board.marks.first?.progress ?? 0, body = m.bodyRevision, ink = board.geometryRevision, used = runner.displaysInUse
            beside = 7; m.desktopChanged()
            let body2 = m.bodyRevision
            let untouched = body2 == body && board.geometryRevision == ink && m.heldTool != nil
            while !runner.idle && Date() < begun { try? await Task.sleep(for: .milliseconds(16)) }
            m.desktopChanged(screens: true)
            check("screens rearranged end what stood on them, with the desktops the same", m.bodyRevision == body2 + 1 && board.geometryRevision == ink + 1)
            check("a desktop switched on another screen doesn't stop the drawing",
                  half > 0 && half < 1 && used == [1] && untouched && board.marks.first?.progress == 1)
            board.clear(); m.drawOnScreen([line], on: display, act: ("none", 0))
            let beforeSwitch = feet
            space = 3; m.desktopChanged()
            try? await Task.sleep(for: .seconds(1.1))
            check("switching desktops never walks or draws on the new Space", feet == beforeSwitch && board.showing.isEmpty && board.marks.first?.since == nil)
            runner.stop(); space = 1; m.desktopChanged(); runner.resumeDrawing()
            check("Stop cannot resurrect an unfinished route", board.isEmpty && runner.idle)
            var frames = 0, direction = Set<Int>(), released = 0
            feet = CGPoint(x: -250, y: 300)
            let carry = Errands.Act(at: CGPoint(x: -780, y: 300), scene: "", seconds: 0, carrying: { p, dir in
                direction.insert(dir)
                let grip = StickerCarry.held(at: p, facing: dir)
                if abs(grip.midX - feet.x - CGFloat(dir) * 34) < 0.01 { frames += 1 }
            })
            _ = runner.join([carry], ended: { released += 1 })
            try? await Task.sleep(for: .milliseconds(140))
            runner.stop()
            try? await Task.sleep(for: .milliseconds(50))
            check("one grip across intermediate frames, released once on Stop", frames > 3 && direction.count == 1 && released == 1)
            exit(failures == 0 ? 0 : 1)
        }
        NSApplication.shared.run()
    }

    static func drawings(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-drawings" else { return }
        Task { @MainActor in
            var wrong = 0
            func check(_ what: String, _ ok: Bool) {
                print(ok ? "PASS" : "FAIL", what)
                if !ok { wrong += 1 }
            }
            let display = CGRect(x: 0, y: 0, width: 1000, height: 800)
            let mark = Mark(kind: .cross, points: [CGPoint(x: 0.2, y: 0.2)])
            let board = Whiteboard(), now = Date()
            board.add([mark], on: display, front: "com.example.notes")
            let ids = board.showing.map(\.id)
            board.checkWindow()
            check("CHAR-147 opening Buddy preserves the drawing", ids.count == 1 && board.showing.map(\.id) == ids)
            board.checkWindow()
            check("CHAR-147 switching apps preserves the same marks", board.showing.map(\.id) == ids)

            // Independent fixtures keep a lost drawing from causing cascading failures.
            let tracker = Model()
            var captures = 0
            tracker.lookAtScreen = { captures += 1; return nil }
            tracker.takeLook = { captures += 1; return nil }
            let w = tracker.whiteboard
            var bounds: CGRect? = CGRect(x: 100, y: 100, width: 400, height: 300)
            var reads = 0, owner = 1, space: UInt64 = 10
            w.displays = { [(UInt32(1), display)] }
            w.spaceMap = { [1: space] }
            w.geometry = { _ in reads += 1; return bounds.map { Whiteboard.Geometry(owner: owner, bounds: $0) } }
            for _ in 0..<1000 { w.checkWindow() }
            check("no geometry reads while unattached", reads == 0)
            w.add([mark], on: display, front: nil)
            let original = w.showing.map(\.id)
            w.follow(42)
            bounds = CGRect(x: 200, y: 180, width: 400, height: 300)
            w.checkWindow()
            let moved = w.marks.first?.mark.points.first ?? .zero
            check("CHAR-146 the mark follows the window with geometry alone", reads == 2 && abs(moved.x - 0.3) < 0.001 && abs(moved.y - 0.3) < 0.001)
            owner = 2; w.checkWindow()
            check("reused window ID detaches", !w.isFollowing)
            w.follow(42); bounds?.size.width = 500; w.checkWindow()
            check("resizing freezes the mark", !w.isFollowing && w.marks.first?.mark.points.first == moved)
            w.follow(42); space = 11; tracker.desktopChanged()
            check("another desktop never inherits an attachment or its marks", !w.isFollowing && w.showing.isEmpty)
            space = 10; tracker.desktopChanged()
            check("returning restores the original marks", original.count == 1 && w.showing.map(\.id) == original)
            w.follow(42); bounds = nil; w.checkWindow()
            check("CHAR-147 closing the source window preserves the drawing", !w.isFollowing && w.showing.count == 1)
            check("moves, Space switches and window loss request no screen pictures", captures == 0 && tracker.desktopRevision == 2)
            let other = display.offsetBy(dx: 1000, dy: 0)
            board.add([mark], on: other, front: nil)
            check("CHAR-147 drawing on a second display keeps the first mark", board.showing.map(\.display) == [display, other])
            let retained = board.showing.map(\.id)
            let declined = board.add(Array(repeating: mark, count: Mark.kept), on: other, front: nil)
            check("CHAR-147 capacity refuses new marks without evicting old marks",
                  declined == 2 && Array(board.showing.prefix(2).map(\.id)) == retained)
            board.setHidden(true)
            board.setHidden(false)
            check("CHAR-147 sharing recovery retains both display drawings", Array(board.showing.prefix(2).map(\.id)) == retained)
            board.wipe(Set(retained.prefix(1)), now: now)
            board.sweep(now: now + 1)
            check("CHAR-147 targeted erase leaves other marks alone", board.showing.first?.id == retained.last)
            let fill = Whiteboard()
            fill.displays = { [(id: UInt32(11), frame: display), (id: UInt32(12), frame: other)] }
            fill.add(Array(repeating: mark, count: Mark.kept), on: display, front: nil)
            let oldIDs = Set(fill.showing.map(\.id))
            let replacementDeclined = fill.add([mark], on: other, front: nil, replacing: oldIDs)
            fill.wipe(oldIDs, now: now)
            fill.sweep(now: now + 1)
            check("CHAR-147 full drawing accepts explicit replacement and retains the newly added mark",
                  replacementDeclined == 0 && fill.showing.count == 1 && fill.showing.first?.displayID == 12)
            fill.displays = { [(id: UInt32(11), frame: other), (id: UInt32(12), frame: display)] }
            check("CHAR-147 a display moving keeps the marks with its identity",
                  fill.screen == display && fill.showing.first?.displayID == 12)
            print("failures:", wrong)
            exit(wrong == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }
}
