import Foundation

extension SelfTests {
    @MainActor static func inboxChecks(_ check: (String,Bool) -> Void) {
        let highWater = UserDefaults.standard.object(forKey: "factNumber")
        defer { UserDefaults.standard.set(highWater, forKey: "factNumber") }
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        do {
            let source = dir.appending(path: "sources.json")
            let legacy = ["https://example.org/old", "private subject"]
            let old = [Follow.Kind.search, .connector, .feed].map { kind in
                Follow(name: "Trial", kind: kind, source: "synthetic", seen: legacy)
            }
            Store.save(old, to: source)
            let host = Model()
            host.followFile = source
            host.loadFollows()
            let encoded = (try? String(contentsOf: source, encoding: .utf8)) ?? ""
            check("inbox: upgrade stores source-specific fingerprints without titles and links",
                  !encoded.isEmpty && legacy.allSatisfy { !encoded.contains($0) } &&
                  old.allSatisfy { previous in host.follows.contains { $0.id == previous.id && $0.seen == legacy.map(previous.fingerprint) } })
            let again = Model()
            again.followFile = source
            again.loadFollows()
            check("inbox: restart preserves duplicate fingerprints", again.follows.map(\.seen) == host.follows.map(\.seen) &&
                  old[0].fingerprint(legacy[0]) != old[1].fingerprint(legacy[0]))
            let when = Date()
            for follow in old.prefix(2) {
                host.facts = (1...8).map { n in
                    Fact(n: n, category: "topic", source: follow.name, text: "story \(n)", added: when, followID: follow.id)
                }
                host.facts.append(Fact(n:9,category:"topic",source:"Trial",text:"private",added:when,followID:old[2].id))
                host.facts.append(Fact(n:10,category:"topic",source:"Trial",text:"removed",added:when,followID:follow.id,archivedAt:when))
                let recent = host.recentSearchHints(for:follow,now:when.addingTimeInterval(48*3600-1))
                let later = when.addingTimeInterval(48*3600)
                check("inbox: five same-source search hints expire at 48 hours without deleting unheard \(follow.kind.rawValue)",
                      recent == ["story 8","story 7","story 6","story 5","story 4"] &&
                      host.recentSearchHints(for:follow,now:later).isEmpty && host.waitingFacts(now:later).count == 9)
            }
        }
        connectorInboxChecks(dir, check)
        durableInboxChecks(dir, check)
        discretionaryNews(check)
        let first = Follow(name: "Science", kind: .feed, source: "https://example.org/a")
        let other = Follow(name: "Other", kind: .feed, source: "https://example.org/b")
        let now = Date(), file = dir.appending(path: "facts.json")
        let rows = (1...400).map { FeedEntry(id: "item-\($0)", title: "Same | headline", link: "", date: nil) }
        let q = Model()
        q.factFile = file
        q.follows = [first,other]
        check("inbox: retain distinct source IDs even for identical titles",
              q.ingest(rows + rows.prefix(1), from: first, now: now) && q.facts.count == 400 &&
              q.facts.first?.text == "\"Same / headline\"" && q.factsNew == ["feed"])
        guard q.facts.count == 400 else { return }
        let restarted = Model()
        restarted.factFile = file
        restarted.follows = q.follows
        restarted.loadFacts()
        check("inbox: crash between queue and cursor writes cannot repeat a burst",
              restarted.ingest(rows, from: first, now: now) && restarted.facts == q.facts &&
              restarted.feedDigest(now: now, page: 40).contains("#400") &&
              restarted.previewNews(restarted.waitingFacts(now: now)).count <= 5)
        let IDs = Array(1...150)
        let covered = restarted.recordDelivery(NewsDelivery(numbers: IDs, fromLook: false), .spoken, now: now)
        let cutoff = now.addingTimeInterval(48*3600)
        check("inbox: grouped history keeps every covered ID until exactly 48 hours",
              covered.map(\.n) == IDs && restarted.newsSnapshot(now: cutoff.addingTimeInterval(-1)).delivered.count == 150 &&
              restarted.newsSnapshot(now: cutoff).delivered.isEmpty)
        restarted.expireHistory(now: cutoff)
        check("inbox: expiry removes delivered content from disk and leaves unheard content",
              restarted.waitingFacts(now: cutoff.addingTimeInterval(10*86400)).count == 250 &&
              Store.load([Fact].self, from: file)?.count == 250)
        _ = restarted.ingest([rows[0]], from: other, now: cutoff)
        restarted.facts[0].postponedUntil = cutoff.addingTimeInterval(3600)
        restarted.facts.append(Fact(n: 502,category:"feed",source:first.name,text:"legacy",added:now))
        restarted.facts.append(Fact(n: 503,category:"sticker",source:first.name,text:"mine",added:cutoff))
        let retiring = restarted.facts[1]
        restarted.daytime = [DaytimeTopic(items:[retiring], words:"old", turn:1)]
        restarted.morningQueue = [MorningPart(topic:"news", text:"old", numbers:[retiring.n]),
                                  MorningPart(topic:"other", text:"keep", numbers:[501])]
        restarted.pendingNews = NewsDelivery(numbers:[retiring.n], fromLook:true)
        restarted.text = "old"
        let stopped = restarted.followsTool(["action":"stop","which":first.name])
        check("inbox: unfollow withdraws active and prepared batches before a follow-up",
              restarted.daytime.isEmpty && restarted.morningQueue.map(\.text) == ["keep"] &&
              restarted.pendingNews == nil && restarted.text.isEmpty && restarted.interruptedTopic == nil)
        check("inbox: unfollow drops postponed, waiting and legacy news only from that follow",
              stopped.0 && restarted.facts.count == 2 && restarted.facts.first?.followID == other.id &&
              restarted.facts.last?.text == "mine" && Store.load([Fact].self, from:file) == restarted.facts)
        check("inbox: the Settings action also removes its source immediately",
              restarted.stopFollowing([other]) && restarted.facts.map(\.text) == ["mine"])
        let blocked = Model()
        blocked.factFile = file.appending(path: "not-a-directory")
        check("inbox: a blocked store leaves no false success or published IDs",
              !blocked.ingest(rows, from:first, now:now) && blocked.inboxStorageFailed && blocked.facts.isEmpty && blocked.factNumber == 0)
    }
}

extension SelfTests {
    @MainActor static func connectorInboxChecks(_ dir: URL, _ check: (String,Bool) -> Void) {
        let defaults = UserDefaults.standard
        let domain = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        let saved = defaults.object(forKey: "connectorsOff")
        defer {
            defaults.set(saved, forKey: "connectorsOff")
            defaults.setVolatileDomain(domain, forName: UserDefaults.argumentDomain)
        }
        defaults.setVolatileDomain(domain.filter { $0.key != "connectorsOff" }, forName: UserDefaults.argumentDomain)
        defaults.set([String](), forKey: "connectorsOff")
        let now = Date(), file = dir.appending(path: "private.json")
        let service = Connector(["key":"Private_key","name":"Private","status":"connected"])
        var follow = Follow(name:"Work", kind:.connector, source:"recent", connector:service.name,
                            connectorKey:service.key, seen:["private link"])
        follow.migrateSeen()
        let other = Follow(name:"Work", kind:.connector, source:"other", connector:"Other")
        let m = Model()
        m.testSend = { _ in }
        let changed = Connector(["key":"Other_key","name":"Private","status":"connected"])
        let web = Follow(name:"Web",kind:.search,source:"public")
        let page = Follow(name:"Page",kind:.page,source:"https://example.org")
        let feed = Follow(name:"Feed",kind:.feed,source:"https://example.org")
        check("providers: no lookup fallback for disconnected or same-name replacement services",
              FollowProvider.lookupGroups([page,feed,follow,web],connectors:[changed]) == [[web]] &&
              FollowProvider.lookupGroups([page,feed,follow,web],connectors:[service]) == [[web],[follow]] &&
              FollowProvider(page, connectors:[]) == .page && FollowProvider(feed, connectors:[]) == .feed &&
              FollowOperation(rawValue:"follows") == .follows && FollowOperation(rawValue:"follow") == .follow)
        m.connectors = [service]
        m.factFile = file
        m.followFile = dir.appending(path:"private-follows.json")
        m.follows = [follow,other]
        m.followsChanged()
        let privateItem = Fact(n:1, category:"mail", source:"Work", text:"postponed", added:now, followID:follow.id,
                               postponedUntil:now.addingTimeInterval(600))
        let foreign = Fact(n:2, category:"mail", source:"Work", text:"unrelated", added:now, followID:other.id, connectorKey:"Other")
        let history = Fact(n:3, category:"task", source:"Work", text:"heard", added:now, told:now, followID:follow.id)
        let orphan = Fact(n:4, category:"connector", source:"Removed", text:"archived", added:now, followID:UUID(),
                          connectorKey:service.key, archivedAt:now)
        m.facts = [privateItem,foreign,history,orphan]
        m.factsChanged()
        m.daytime = [DaytimeTopic(items:[privateItem], words:"retire", turn:1)]
        m.morningQueue = [MorningPart(topic:"news",text:"count",numbers:[1,3])]
        m.pendingNews = NewsDelivery(numbers:[3],fromLook:true)
        m.text = "private card"
        m.followLookup = (81,[follow.id],now)
        m.recentTopic = DeliveredTopic(at:now, reference:.connector("mail"), providerID:"mail", deliveredIDs:[1,3])
        m.interruptedTopic = (now,[3])
        m.setConnector(service,disabled:true)
        check("connector off: only its records removed from memory, disk and prepared delivery",
              Connectors.off.contains(service.key) && m.facts == [foreign] && Store.load([Fact].self,from:file) == [foreign] &&
              m.pendingNews == nil && m.text.isEmpty && m.daytime.isEmpty && m.morningQueue.isEmpty &&
              m.follows == [follow,other] && m.followLookup == nil && m.recentTopic == nil && m.interruptedTopic == nil)
        let restart = Model()
        restart.follows = [follow,other]
        restart.follows[0].news = ["legacy pending"]
        restart.factFile = file
        Store.save([privateItem,foreign,history],to:file)
        restart.loadFacts()
        check("connector off: restart cleans interrupted deletion and old pending lines before replay",
              restart.facts == [foreign] && restart.follows[0] == follow && Store.load([Fact].self,from:file) == [foreign])
        m.setConnector(service,disabled:false)
        let late: [String:Any] = ["id":81,"items":[["n":1,"text":"late"]]]
        m.followsFound(late,now:now)
        check("connector off: immediate re-enable cannot accept retired results or reset fingerprints",
              !Connectors.off.contains(service.key) && m.follows[0] == follow && m.facts == [foreign])
        m.followLookup = (81,[follow.id],now)
        m.connectors = []
        m.followsFound(late,now:now)
        check("connector offline: late results ignored without deleting existing news",m.facts == [foreign] && m.follows[0] == follow)
        m.facts = [privateItem,foreign]
        m.factFile = file.appending(path:"blocked")
        m.setConnector(service,disabled:true)
        m.setConnector(service,disabled:false)
        check("connector off: failed disk cleanup prevents re-enable",m.facts == [foreign] && m.inboxStorageFailed && Connectors.off.contains(service.key))
        m.factFile = file
        m.setConnector(service,disabled:false)
        check("connector off: cleanup retried before restoring access",!Connectors.off.contains(service.key) && !m.inboxStorageFailed)
    }
}

extension SelfTests {
    @MainActor static func durableInboxChecks(_ dir: URL, _ check: (String,Bool) -> Void) {
        let now = Date(), file = dir.appending(path:"durable.json")
        let sources = [Follow(name:"A",kind:.search,source:"trial"),
                       Follow(name:"B",kind:.connector,source:"trial",connector:"Tracker")]
        let rows = (1...48).map { ["text":"Subject \($0)", "kind":"mail"] as [String:Any] }
        let q = Model()
        q.factFile = file
        q.follows = sources
        for i in sources.indices { q.ingestLookup(rows, at:i, since:now, now:now) }
        let r = Model()
        r.factFile = file
        r.follows = sources
        r.loadFacts()
        for i in sources.indices { r.ingestLookup(rows, at:i, since:now, now:now) }
        check("inbox: a replay with old cursors preserves both owners and all items beyond the hint limit",
              r.facts == q.facts && r.facts.count == 96 && Set(r.facts.compactMap(\.entryID)).count == 96 &&
              r.follows.allSatisfy { $0.found == now && $0.seen.count == Follow.foundKept })
        let blocked = file.appending(path:"not-a-directory")
        r.factFile = blocked
        var legacy = sources[1]
        legacy.news = ["same", "same"]
        let migration = Model()
        migration.follows = [legacy]
        migration.factFile = blocked
        migration.migratePendingLines()
        check("inbox: blocked migration retains original buffered news", migration.follows == [legacy] && migration.facts.isEmpty)
        migration.factFile = dir.appending(path:"old-lines.json")
        migration.migratePendingLines()
        migration.follows = [legacy]
        migration.loadFacts()
        check("inbox: old lines survive a replay even with identical subjects", migration.follows[0].news.isEmpty &&
              migration.facts.count == 2 && Set(migration.facts.compactMap(\.entryID)).count == 2)
        let before = r.follows[0]
        r.ingestLookup([["text":"New"]], at:0, since:now.addingTimeInterval(60), now:now)
        let batch = NewsDelivery(numbers:[1,3,5],fromLook:false)
        let result = r.recordDelivery(batch,.spoken,now:now)
        let action = r.followsTool(["action":"archive","items":[1]])
        check("inbox: failed writes publish no observation, delivery, cooldown or archive",
              r.inboxStorageFailed && r.follows[0].seen == before.seen && r.follows[0].found == before.found &&
              result.isEmpty && !action.0 && r.queueDeliveredAt == nil && r.facts == q.facts)
        r.factFile = file
        _ = r.recordDelivery(batch,.acknowledged,now:now)
        let after = Model()
        after.factFile = file
        after.loadFacts()
        check("inbox: only acknowledged IDs stay delivered after restart",
              after.facts.filter { $0.delivery == .acknowledged }.map(\.n) == batch.numbers &&
              after.waitingFacts(now:now).count == 93)
        do {
            let list = Model()
            list.facts = (1...23).map { Fact(n:$0,category:"feed",source:"Test",text:"item \($0)",added:now) }
            func shown(_ page: Int) -> [Int] { let text = list.factsList(now:now,page:page).components(separatedBy:"Told lately:")[0]; return (1...23).filter { text.contains("#\($0) ") } }
            let second = shown(2)
            for n in second { list.facts[list.facts.firstIndex { $0.n == n }!].told = now }
            check("inbox: the page after a told one still finds what waits, never \"nothing waits\"",
                  second == Array(11...20) && shown(3) == Array(1...10) && shown(2) == [21,22,23] && list.feedDigest(now:now,page:3).contains("#1,"))
            for i in list.facts.indices { list.facts[i].told = now }
            check("inbox: with everything told, nothing waits on any page", shown(1).isEmpty && list.factsList(now:now,page:2).contains("Told lately:"))
        }
        let crowd = Model()
        let waiting = (1...20).map { Fact(n:$0,category:$0 <= 8 ? "task" : "feed",source:"Test",text:"same",added:now) }
        for i in 1...21 {
            let preview = crowd.previewNews(waiting)
            crowd.newsPreviews[i] = Set(preview.map(\.n))
            for item in preview { crowd.newsLastPreview[item.n] = i }
        }
        check("inbox: repeated silent looks eventually expose every item despite eight priority-one reminders",
              crowd.newsPreviews[1] == [1,2,3,4,5] && crowd.newsLastPreview.count == waiting.count)
    }
}

extension SelfTests {
    @MainActor static func discretionaryNews(_ check: (String,Bool) -> Void) {
        let host = Model(), now = Date()
        host.facts = (1...24).map { Fact(n:$0,category:"feed",source:"Trial",text:"Headline \($0)",added:now) }
        host.newsPreviews[1] = [1,2,3,4,5]
        let silence = host.lookItems(nil,id:1,now:now)
        let alternate = host.lookItems([4,2],id:1,now:now)
        let single = host.lookItems(5,id:1,now:now)
        let digest = host.feedDigest(now:now,page:3)
        check("choice: silence, a single update and a different grouping are valid without consuming items",
              silence.isEmpty && alternate.map(\.n) == [4,2] && single.map(\.n) == [5] &&
              host.lookItems([2,24],id:1,now:now).isEmpty && digest.contains("#24") &&
              !digest.contains("Headline") && !digest.contains("#20") && host.facts.allSatisfy { $0.told == nil })
    }
}
