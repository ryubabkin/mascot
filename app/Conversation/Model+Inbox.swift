import Foundation

extension Fact {
    static func cleanLine(_ text: String) -> String {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ").replacingOccurrences(of: "|", with: "/")
            .replacingOccurrences(of: ";", with: ",").replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")")
        return String(flat.prefix(textLongest))
    }
    var historyDeadline: Date? { (told ?? archivedAt)?.addingTimeInterval(Self.historyWindow) }
    func inHistory(_ now: Date) -> Bool { told != nil && (historyDeadline ?? .distantPast) > now }
}

@MainActor extension Model {
    // The cursor is never a source of readable hints. Unheard older news
    // remains retrievable locally but is not returned to a scheduled search.
    func recentSearchHints(for follow: Follow, now: Date) -> [String] {
        guard follow.kind == .search || follow.kind == .connector else { return [] }
        var hints: [String] = []
        for item in facts.reversed() where item.followID == follow.id && item.archivedAt == nil {
            let age = now.timeIntervalSince(item.added)
            guard age >= 0, age < Fact.historyWindow,
                  item.told == nil || item.inHistory(now) else { continue }
            hints.append(item.link.isEmpty ? item.text.lowercased() : item.link)
            if hints.count == Follow.knownTold { break }
        }
        return hints
    }

    // First persist the complete batch. Only then may the poller advance its
    // cursor. If interrupted between writes, replay joins on source and ID.
    func ingest(_ entries: [FeedEntry], from follow: Follow, now: Date) -> Bool {
        var known = Set(follow.seen)
        for f in facts where f.followID == follow.id {
            if let id = f.entryID { known.insert(id) }
        }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "d MMM"
        var batch: [Fact] = []
        for entry in entries where known.insert(entry.id).inserted {
            let title = entry.title.isEmpty ? (entry.link.isEmpty ? follow.name : entry.link) : entry.title
            let stamp = entry.date.map { ", " + day.string(from: $0) } ?? ""
            let line = Fact.cleanLine("\"\(title)\"\(stamp)")
            batch.append(Fact(n: factNumber + batch.count + 1, category: "feed", source: follow.name,
                              text: line, link: Feed.link(entry.link), added: now, followID: follow.id, entryID: entry.id))
        }
        return appendInbox(batch)
    }

    // A retry after a crash must match the source AND its local ID. Two
    // unrelated inboxes may have identical subjects or URLs.
    func ingestLookup(_ items: [[String: Any]], at index: Int, since: Date, now: Date) {
        var source = follows[index]
        source.migrateSeen()
        var known = Set(source.seen)
        for fact in facts where fact.followID == source.id {
            known.insert(fact.entryID ?? source.fingerprint(fact.link.isEmpty ? fact.text.lowercased() : fact.link))
        }
        var batch = [Fact]()
        var recent = [String]()
        for item in items {
            let text = Feed.plain(item["text"] as? String ?? "", longest: Follow.foundLongest)
            let link = Feed.link(item["link"] as? String ?? "")
            let key = source.fingerprint(link.isEmpty ? text.lowercased() : link)
            guard !text.isEmpty else { continue }
            recent.append(key)
            guard known.insert(key).inserted else { continue }
            let kind = item["kind"] as? String ?? ""
            let category = source.kind == .search ? "topic" : ["task","mail"].contains(kind) ? kind : "connector"
            batch.append(Fact(n: factNumber + batch.count + 1, category: category, source: source.name,
                              text: Fact.cleanLine(text), link: link, added: now, followID: source.id,
                              entryID: key, connectorKey: source.ownerKey))
        }
        guard appendInbox(batch) else { follows[index].failures += 1; return }
        var unique = Set<String>()
        source.seen = Array((recent.reversed() + source.seen).filter { unique.insert($0).inserted }.prefix(Follow.foundKept))
        source.failures = 0
        source.found = since
        follows[index] = source
    }

    // Old versions buffered display lines on the follow. Keep the source
    // copy until the entire migration is durable, including identical lines.
    func migratePendingLines() {
        var batch = [Fact]()
        let owners = follows.indices.filter { !follows[$0].news.isEmpty }
        guard !owners.isEmpty else { return }
        let known = Set(facts.compactMap(\.entryID))
        for index in owners {
            let follow = follows[index]
            let kind = follow.kind == .feed ? "feed" : follow.kind == .search ? "topic" : "connector"
            for (offset,line) in follow.news.enumerated() {
                let id = follow.fingerprint("legacy:\(offset):" + line)
                guard !known.contains(id) else { continue }
                batch.append(Fact(n: factNumber + batch.count + 1, category: kind, source: follow.name,
                                  text: Fact.cleanLine(line), added: Date(), followID: follow.id,
                                  entryID: id, connectorKey: follow.ownerKey))
            }
        }
        guard appendInbox(batch) else { return }
        for index in owners { follows[index].news = [] }
        followsChanged()
    }

    private func appendInbox(_ batch: [Fact]) -> Bool {
        guard !batch.isEmpty else { return true }
        let next = facts + batch
        guard commitInbox(next) else { return false }
        factNumber += batch.count
        UserDefaults.standard.set(factNumber, forKey: "factNumber")
        for category in Set(batch.map(\.category)).sorted() { factsNew.append(category) }
        return true
    }

    func commitInbox(_ next: [Fact]) -> Bool {
        guard persistInbox(next) else { return false }
        facts = next
        historyCheck = .distantPast
        return true
    }

    func persistInbox(_ next: [Fact]) -> Bool {
        guard let factFile else { return Self.underTest }
        let ok = Store.saveChecked(next, to: factFile)
        if inboxStorageFailed != !ok { inboxStorageFailed = !ok }
        return ok
    }

    // synced: they left the list they came with, rather than being stopped by the user.
    func stopFollowing(_ removed: [Follow], synced: Bool = false) -> Bool {
        let ids = Set(removed.map(\.id))
        let remaining = follows.filter { !ids.contains($0.id) }
        let next = facts.filter { fact in
            guard fact.told == nil || fact.recurs else { return true }
            if let owner = fact.followID { return !ids.contains(owner) }
            // Older queue entries stored the display name only. Never use
            // fuzzy matching, or remove another source with the same name.
            guard ["feed", "topic", "connector", "task", "mail"].contains(fact.category) else { return true }
            return !removed.contains { $0.name == fact.source } || remaining.contains { $0.name == fact.source }
        }
        // Commit removal before clearing the queue. After a crash the
        // startup check drops pending items whose exact owner no longer exists.
        let original = follows
        follows = remaining
        guard followsChanged() else { follows = original; return false }
        if !synced { youtubeDropped(removed) }
        if next.count != facts.count {
            let removed = Set(facts.map(\.n)).subtracting(next.map(\.n))
            facts = next
            withdrawInbox(removed)
            factsChanged()
        }
        return true
    }

    func expireHistory(now: Date) {
        guard now >= historyCheck else { return }
        let retained = facts.filter { ($0.historyDeadline ?? .distantFuture) > now }
        if retained.count != facts.count {
            facts = retained
            factsChanged()
        }
        historyCheck = facts.compactMap(\.historyDeadline).min() ?? .distantFuture
    }
}

@MainActor extension Model {
    func setConnector(_ connector: Connector, disabled: Bool) {
        if !disabled {
            // Never reopen a connector while a failed cleanup could reappear on restart.
            if inboxStorageFailed {
                guard followsChanged(), persistInbox(facts) else { return }
            }
            Connectors.set(off: connector.key, false)
            return
        }
        connectorRevisions[connector.key, default: 0] += 1
        Connectors.set(off: connector.key, true)
        reconcileConnectorInbox(disabled: [connector.key])
    }

    // Also run at launch, before migrating any legacy pending lines. Losing
    // connectivity alone never deletes the user's inbox.
    func reconcileConnectorInbox(disabled: Set<String>) {
        var owners = [UUID: String]()
        var legacy = [String: Set<String>]()
        var clearedLines = false
        for i in follows.indices where follows[i].kind == .connector {
            guard let key = follows[i].ownerKey else { continue }
            owners[follows[i].id] = key
            legacy[follows[i].name, default: []].insert(key)
            if disabled.contains(key), !follows[i].news.isEmpty {
                follows[i].news = []
                clearedLines = true
            }
        }
        if let lookup = followLookup, lookup.follows.contains(where: { owners[$0].map(disabled.contains) == true }) {
            // Poll batches belong to one connector. Retire the request ID even
            // if the user enables the connector again before its answer arrives.
            followLookup = nil
            topicPausedAt = nil
            topicPausedSeconds = 0
        }
        var removed = Set<Int>(), upgraded = false
        for i in facts.indices where ["task", "mail", "connector"].contains(facts[i].category) {
            if facts[i].connectorKey == nil {
                let keys = legacy[facts[i].source]
                let key = facts[i].followID.flatMap { owners[$0] } ??
                    (facts[i].followID == nil && keys?.count == 1 ? keys?.first : nil)
                if let key { facts[i].connectorKey = key; upgraded = true }
            }
            if let key = facts[i].connectorKey, disabled.contains(key) { removed.insert(facts[i].n) }
        }
        if !removed.isEmpty {
            facts.removeAll { removed.contains($0.n) }
            withdrawInbox(removed)
        }
        if upgraded || !removed.isEmpty { factsChanged() }
        if clearedLines { followsChanged() }
    }

    // Unfollowing and switching off a connector both revoke prepared delivery.
    // Keep mixed groups pending for a new summary using only surviving facts.
    private func withdrawInbox(_ removed: Set<Int>) {
        lookAnswer = nil
        lookFloor = aroundId + 1
        listedNews?.waiting.subtract(removed)
        daytime.removeAll { topic in topic.items.contains { removed.contains($0.n) } }
        if daytime.isEmpty { daytimeReady = nil }
        morningQueue.removeAll { !removed.isDisjoint(with: $0.numbers) }
        if let active = morningActive, !removed.isDisjoint(with: active.part.numbers) {
            morningActive = nil
            stop(now: true)
            clearAnswer()
        } else if let batch = pendingNews, !removed.isDisjoint(with: batch.numbers) {
            if batch.audio != nil { speaker.stop() }
            clearAnswer()
        }
        // clearAnswer can record the interrupted batch. Invalidate after
        // every playback callback so it cannot recreate a withdrawn hint.
        if let recentTopic, !removed.isDisjoint(with: recentTopic.deliveredIDs) { self.recentTopic = nil }
        if let interruptedTopic, !removed.isDisjoint(with: interruptedTopic.ids) { self.interruptedTopic = nil }
    }
}
