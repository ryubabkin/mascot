import Foundation

enum FollowOperation: String { case follow, follows }

// Public pages remain change events. Only the two lookup providers use
// agent sessions. A missing connector must never fall through to web search.
enum FollowProvider: Hashable {
    case feed, page, search, connector(String)

    init?(_ follow: Follow, connectors: [Connector]) {
        switch follow.kind {
        case .feed: self = .feed
        case .page: self = .page
        case .search: self = .search
        case .connector:
            guard let name = follow.connector, let key = follow.ownerKey,
                  !Connectors.off.contains(key),
                  connectors.contains(where: { $0.key == key && $0.name == name && $0.status == "connected" }) else { return nil }
            self = .connector(key)
        }
    }

    var connectorKey: String? { if case .connector(let key) = self { return key }; return nil }
    var lookup: Bool { self == .search || connectorKey != nil }

    static func lookupGroups(_ follows: [Follow], connectors: [Connector]) -> [[Follow]] {
        var groups = [FollowProvider:[Follow]]()
        for item in follows where item.kind == .search || item.kind == .connector {
            guard let provider = Self(item, connectors: connectors) else { continue }
            groups[provider, default: []].append(item)
        }
        return groups.keys.sorted { ($0.connectorKey ?? "") < ($1.connectorKey ?? "") }.compactMap { groups[$0] }
    }
}

@MainActor extension Model {
    func handleFollow(_ operation: FollowOperation, id: Int, args: [String:Any]) {
        switch operation {
        case .follow:        // asked for with a card first, which shows the address
            guard busy else { send(["type": "app_result", "id": id, "ok": false, "text": "That isn't possible now."]); return }
            let mine = turn
            Task { [self] in
                let done = await addFollow(args, still: { [unowned self] in busy && turn == mine })
                send(["type": "app_result", "id": id, "ok": done.0, "text": done.1])
            }
        case .follows:
            let done = busy ? followsTool(args) : (false, "That isn't possible now.")
            send(["type": "app_result", "id": id, "ok": done.0, "text": done.1])
        }
    }

    // Called a few times a second: what is new is told when it can be; feeds and topics due are fetched or looked up.
    func runFollows(now: Date) {
        expireHistory(now: now)
        for f in follows where f.kind == .page && now >= (f.ends ?? .distantFuture) {
            pageOver(f, f.condition == "changes" ? Language.pick("I've stopped following \(f.pageTitle): its time is up.", "Більше не стежу: \(f.pageTitle), час вийшов.")
                                                 : Language.pick("Nothing came of following \(f.pageTitle). I've stopped.", "Так і не дочекався: \(f.pageTitle). Більше не стежу."))
        }
        guard online else { return }
        for f in follows where f.kind == .page && !pagesLooking.contains(f.id) && Self.followDue(f, now: now) {
            lookAtPage(f, now: now)
        }
        for f in follows where f.kind == .feed && !followsLooking.contains(f.id) && Self.followDue(f, now: now) {
            lookAtFeed(f, now: now)
        }
        if let youtube, Self.youtubeDue(youtube, now: now) { syncYouTube(now: now) }
        lookUpTopics(now: now)
    }
}
