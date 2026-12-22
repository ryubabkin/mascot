// The user's YouTube subscriptions, kept in step with what Buddy follows: once a day the app reads the public list
// through YouTube's own API and adds or removes the channels, each an ordinary feed (Follows.swift). Code only, no
// tokens. Connected in Settings → Connections; the user's key goes only to Google, in a header, never in an address.
import Foundation

struct YouTubeList: Codable, Equatable {
    var handle: String, channel: String     // as the user gave it, and the account's channel id
    var dropped: [String] = []       // channels the user stopped here though still subscribed: not added again
    var gone: [String] = []          // too many left the list at once: removed only by the user's click
    var checked: Date?, tried: Date?     // last read, last asked
    var problem: YouTube.Problem?, told: YouTube.Problem?     // now, and the last one told since a reading that worked
}

enum YouTube {
    struct Channel: Equatable { var id: String, title: String }
    enum Problem: String, Codable, Error { case handle, hidden, empty, noKey, key, service, quota, network }
    static let tag = "youtube", everyHours = 24.0, retryHours = 1.0
    static let feedApart = 2.0       // seconds between the first fetches of channels added together, so YouTube isn't asked for all at once
    static let mostGone = 5          // more than this leaving at once is asked about first
    static let mostPages = 20        // 50 each: the API gives no more than 1,000
    static let keyHeader = PublicRedirects.keyHeader

    static func isChannel(_ id: String) -> Bool { id.range(of: "^UC[A-Za-z0-9_-]{22}$", options: .regularExpression) != nil && id.count == 24 }
    static func feed(_ channel: String) -> String { "https://www.youtube.com/feeds/videos.xml?channel_id=\(channel)" }
    // The channel a followed feed belongs to; nil for anything that isn't a YouTube channel's feed.
    static func channel(of f: Follow) -> String? {
        guard f.kind == .feed, let parts = URLComponents(string: f.source), let host = parts.host?.lowercased(),
              host == "youtube.com" || host.hasSuffix(".youtube.com"),
              let id = parts.queryItems?.first(where: { $0.name == "channel_id" })?.value, isChannel(id) else { return nil }
        return id
    }
    // "@name", "name", a channel's id, or the address of either.
    static func owner(_ typed: String) -> URLQueryItem? {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.contains("/") {
            guard let url = URL(string: text.contains("://") ? text : "https://" + text), let host = url.host?.lowercased(),
                  host == "youtube.com" || host.hasSuffix(".youtube.com") else { return nil }
            let path = url.path.split(separator: "/").map(String.init)
            guard let first = path.first, first.hasPrefix("@") || (first == "channel" && path.count > 1) else { return nil }
            text = first == "channel" ? path[1] : first
        }
        if isChannel(text) { return URLQueryItem(name: "id", value: text) }
        let name = text.hasPrefix("@") ? String(text.dropFirst()) : text
        guard (1...60).contains(name.count), !name.contains(where: { $0.isWhitespace || "/?&#@+".contains($0) }) else { return nil }
        return URLQueryItem(name: "forHandle", value: "@" + name)
    }
    static func request(_ path: String, _ query: [URLQueryItem], key: String) -> URLRequest {
        var parts = URLComponents(string: "https://www.googleapis.com/youtube/v3/\(path)")!
        parts.queryItems = query
        var request = URLRequest(url: parts.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpShouldHandleCookies = false
        request.setValue(key, forHTTPHeaderField: keyHeader)
        return request
    }
    // Why Google refused, from the reasons its error names.
    static func problem(_ status: Int, _ data: Data) -> Problem {
        let error = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? [String: Any]
        let reasons = ((error?["errors"] as? [[String: Any]] ?? []) + (error?["details"] as? [[String: Any]] ?? [])).compactMap { $0["reason"] as? String }
        let has = { (names: String...) in reasons.contains(where: names.contains) }
        if has("subscriptionForbidden") { return .hidden }
        if has("subscriberNotFound", "channelNotFound") { return .handle }
        if has("quotaExceeded", "rateLimitExceeded", "dailyLimitExceeded") || status == 429 { return .quota }
        if has("accessNotConfigured", "SERVICE_DISABLED", "API_KEY_SERVICE_BLOCKED") { return .service }
        if has("keyInvalid", "API_KEY_INVALID", "keyExpired") || status == 401 || status == 403 { return .key }
        return .network
    }

    // One reading. Everything it asks goes through `fetch`, so the self-tests never reach Google.
    struct Reader {
        var key: String
        var fetch: (URLRequest) async throws -> (Data, URLResponse)

        private func json(_ path: String, _ query: [URLQueryItem]) async throws(Problem) -> [String: Any] {
            guard let (data, response) = try? await fetch(YouTube.request(path, query, key: key)), let http = response as? HTTPURLResponse,
                  data.count <= 3_000_000 else { throw .network }
            guard http.statusCode == 200 else { throw YouTube.problem(http.statusCode, data) }
            guard let body = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw .network }
            return body
        }
        private func channels(_ body: [String: Any]) -> [Channel] {
            (body["items"] as? [[String: Any]] ?? []).compactMap {
                guard let s = $0["snippet"] as? [String: Any], let id = (s["resourceId"] as? [String: Any])?["channelId"] as? String, YouTube.isChannel(id) else { return nil }
                return Channel(id: id, title: Feed.plain(s["title"] as? String ?? "", longest: Follow.longestName))
            }
        }
        func account(_ typed: String) async throws(Problem) -> String {
            guard let who = YouTube.owner(typed) else { throw .handle }
            let body = try await json("channels", [URLQueryItem(name: "part", value: "id"), who])
            guard let id = (body["items"] as? [[String: Any]])?.first?["id"] as? String, YouTube.isChannel(id) else { throw .handle }
            return id
        }
        // The whole list or a failure, never a part of it.
        func subscriptions(of account: String) async throws(Problem) -> [Channel] {
            var all: [Channel] = [], page: String?
            for _ in 0..<YouTube.mostPages {
                var query = [URLQueryItem(name: "part", value: "snippet"), URLQueryItem(name: "channelId", value: account),
                             URLQueryItem(name: "maxResults", value: "50"), URLQueryItem(name: "order", value: "alphabetical")]
                if let page { query.append(URLQueryItem(name: "pageToken", value: page)) }
                let body = try await json("subscriptions", query)
                all += channels(body)
                page = body["nextPageToken"] as? String
                if page == nil { break }
            }
            guard !all.isEmpty else { throw .empty }
            var known = Set<String>()
            return all.filter { known.insert($0.id).inserted }
        }
        // Which of these are really no longer subscribed to: asked by name, since a list can come back incomplete.
        func absent(_ missing: [String], from account: String) async throws(Problem) -> Set<String> {
            var left = Set(missing)
            for start in stride(from: 0, to: missing.count, by: 50) {
                let some = missing[start..<min(start + 50, missing.count)]
                let body = try await json("subscriptions", [URLQueryItem(name: "part", value: "snippet"), URLQueryItem(name: "channelId", value: account),
                                                            URLQueryItem(name: "maxResults", value: "50"), URLQueryItem(name: "forChannelId", value: some.joined(separator: ","))])
                left.subtract(channels(body).map(\.id))
            }
            return left
        }
    }
}

@MainActor extension Model {
    // Read at the first look, before anything is kept: Settings shows what would change, and the click takes it.
    struct YouTubeFound: Equatable { var list: YouTubeList, channels: [YouTube.Channel] }

    var youtubeFile: URL? { followFile?.deletingLastPathComponent().appending(path: "youtube.json") }
    func loadYouTube() { youtube = youtubeFile.flatMap { Store.load(YouTubeList.self, from: $0) } }
    private func saveYouTube() {
        guard let file = youtubeFile else { return }
        if let youtube { if !Store.saveChecked(youtube, to: file) { inboxStorageFailed = true } }
        else { try? FileManager.default.removeItem(at: file) }
    }
    private func reader(_ key: String) -> YouTube.Reader { YouTube.Reader(key: key, fetch: fetchFeed) }

    func findYouTube(_ handle: String, key: String) async -> Result<YouTubeFound, YouTube.Problem> {
        record(["event": "service", "service": "YouTube"])
        do throws(YouTube.Problem) {
            let account = try await reader(key).account(handle)
            let channels = try await reader(key).subscriptions(of: account)
            return .success(YouTubeFound(list: YouTubeList(handle: handle.trimmingCharacters(in: .whitespacesAndNewlines), channel: account), channels: channels))
        } catch { return .failure(error) }
    }
    // What the click would add, and the YouTube channels followed now that aren't in the list (they stay).
    func youtubeChanges(_ found: YouTubeFound) -> (new: [String], others: [String]) {
        let followed = Set(follows.compactMap(YouTube.channel)), listed = Set(found.channels.map(\.id))
        return (found.channels.filter { !followed.contains($0.id) }.map(\.title),
                follows.filter { f in YouTube.channel(of: f).map { !listed.contains($0) } ?? false }.map(\.name))
    }
    func connectYouTube(_ found: YouTubeFound, now: Date = Date()) {
        youtube = found.list
        keepInStep(found.channels, absent: [], now: now)
    }
    // The channels stay, as ordinary follows.
    @discardableResult func disconnectYouTube() -> Bool {
        let before = follows
        for i in follows.indices where follows[i].list == YouTube.tag { follows[i].list = nil }
        guard followsChanged() else { follows = before; return false }     // a mark left on disk would count at the next connection
        youtube = nil; saveYouTube()
        return true
    }

    static func youtubeDue(_ l: YouTubeList, now: Date) -> Bool {
        let since = now.timeIntervalSince(l.tried ?? .distantPast)
        return since >= ([.network, .noKey].contains(l.problem) ? YouTube.retryHours : YouTube.everyHours) * 3600 || since < -3600
    }
    func syncYouTube(now: Date) {
        guard let asked = youtube, !youtubeBusy else { return }
        youtubeBusy = true
        record(["event": "service", "service": "YouTube"])
        Task {
            defer { youtubeBusy = false }
            let key = youtubeKey()
            var failure: YouTube.Problem?, channels: [YouTube.Channel] = [], absent: Set<String> = []
            if key.isEmpty { failure = .noKey } else {
                do throws(YouTube.Problem) {
                    channels = try await reader(key).subscriptions(of: asked.channel)
                    let listed = Set(channels.map(\.id))
                    let missing = Set(follows.filter { $0.list == YouTube.tag }.compactMap(YouTube.channel) + asked.dropped).subtracting(listed)
                    if !missing.isEmpty { absent = try await reader(key).absent(missing.sorted(), from: asked.channel) }
                } catch { failure = error }
            }
            guard youtube?.channel == asked.channel else { return }      // disconnected or changed meanwhile
            if let failure {
                // Told once, and only what the user can put right; the rest is tried again.
                let tell = youtube?.told != failure && ![.network, .quota].contains(failure)
                youtube?.tried = now; youtube?.problem = failure
                if tell { youtube?.told = failure }
                saveYouTube()
                if tell {
                    youtubeNotice(Language.pick("I can't read your YouTube subscriptions. Settings → Connections says why.", "Не можу прочитати ваші підписки на YouTube. Причина в Налаштуваннях → «Підключення»."), now: now)
                }
                return
            }
            keepInStep(channels, absent: absent, now: now)
        }
    }
    private func youtubeNotice(_ title: String, now: Date) {
        waitingNotices.append(Notice(id: "youtube|\(now.timeIntervalSince1970)", heading: "YouTube", title: title, detail: ""))
    }

    // `absent`: the channels known to have left the list. Anything else missing from it is left as it is.
    private func keepInStep(_ channels: [YouTube.Channel], absent: Set<String>, now: Date) {
        guard var list = youtube else { return }
        list.dropped.removeAll(where: absent.contains)       // subscribed to again later, it comes back
        var at: [String: Int] = [:]
        for (i, f) in follows.enumerated() { if let id = YouTube.channel(of: f), at[id] == nil { at[id] = i } }
        var added = 0
        for c in channels {
            if let i = at[c.id] { follows[i].list = YouTube.tag; list.dropped.removeAll { $0 == c.id }; continue }
            guard !list.dropped.contains(c.id) else { continue }
            let name = freeName(c.title.isEmpty ? c.id : c.title)
            var made = Follow(name: name, kind: .feed, source: YouTube.feed(c.id), hours: Follow.usualFeedHours)
            made.fingerprinted = true; made.list = YouTube.tag; made.fresh = true
            made.checked = now.addingTimeInterval(Double(added) * YouTube.feedApart - Double(made.hours) * 3600); added += 1
            follows.append(made)
        }
        let left = follows.filter { f in f.list == YouTube.tag && YouTube.channel(of: f).map(absent.contains) == true }
        let asking = left.count > YouTube.mostGone, before = list.gone.isEmpty
        list.gone = asking ? left.compactMap(YouTube.channel) : []
        list.checked = now; list.tried = now; list.problem = nil; list.told = nil
        youtube = list; saveYouTube()
        if asking || left.isEmpty { followsChanged() } else { _ = stopFollowing(left, synced: true) }
        if asking, before {
            youtubeNotice(Language.pick("\(left.count) channels are gone from your YouTube subscriptions. Remove them in Settings → Connections?", "З ваших підписок на YouTube зникло каналів: \(left.count). Прибрати їх? Це в Налаштуваннях → «Підключення»."), now: now)
        }
    }
    // The answer to many gone at once. Kept, they are the user's own follows from now on.
    func youtubeGone(remove: Bool) {
        guard let gone = youtube?.gone, !gone.isEmpty else { return }
        let these = follows.filter { f in f.list == YouTube.tag && YouTube.channel(of: f).map(gone.contains) == true }
        if remove { guard stopFollowing(these, synced: true) else { return } }
        else { for i in follows.indices where these.contains(where: { $0.id == follows[i].id }) { follows[i].list = nil }; followsChanged() }
        youtube?.gone = []; saveYouTube()
    }
    // Stopped by the user while still subscribed: the next reading doesn't bring them back.
    func youtubeDropped(_ removed: [Follow]) {
        let ids = removed.filter { $0.list == YouTube.tag }.compactMap(YouTube.channel)
        guard youtube != nil, !ids.isEmpty else { return }
        youtube?.dropped += ids.filter { youtube?.dropped.contains($0) == false }
        youtube?.gone.removeAll(where: ids.contains)
        saveYouTube()
    }
    func youtubeBringBack(now: Date = Date()) { youtube?.dropped = []; saveYouTube(); syncYouTube(now: now) }
}
