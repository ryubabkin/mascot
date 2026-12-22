// What the user follows: feeds the app fetches by itself, topics with no feed looked up on
// the web at their pace, all due ones in one background session (bridge/follow.mjs), and public pages the app fetches
// for a change or for words. Kept in follows.json in the app's folder; listed in Settings → Notifications.
// A feed's titles are a stranger's words: capped, and told to the conversation as data, never as instructions.
import Foundation
import CryptoKit

struct Follow: Codable, Identifiable, Equatable {
    enum Kind: String, Codable { case feed, search, connector, page }
    var id = UUID()
    var name: String                 // what it follows, in a few words
    var kind: Kind
    var source: String               // a feed's address, the topic to look up, or what to watch for through a connector
    var connector: String?           // the connector's name as listed (items 32, 33), for a follow through one
    var connectorKey: String?        // the provider's exact key, even when the displayed name is truncated
    var ownerKey: String? { connectorKey ?? connector.map(Connectors.key) }
    var page: String?                // the page the feed was found on, when it isn't the feed itself
    var hours: Int = Follow.usualHours   // how often it is fetched or looked up
    var added = Date()
    var checked: Date?               // last fetched or looked up (a topic: when its last lookup began)
    var found: Date?                 // a topic: when its last lookup that worked began; news is asked for since then
    var seen: [String] = []          // local duplicate fingerprints, newest first
    var fingerprinted: Bool?
    func fingerprint(_ value: String) -> String {
        Data(SHA256.hash(data: Data((id.uuidString + "\u{0}" + value).utf8))).base64EncodedString()
    }
    // Old cursors have no timestamps. Convert them locally, never use them
    // as prompt text, and leave the user's actual subscription unchanged.
    mutating func migrateSeen() {
        guard kind != .page, fingerprinted != true else { return }
        seen = seen.map(fingerprint)
        fingerprinted = true
    }
    var list: String?                // the outside list it came with (YouTubeList.swift); nil: the user's own
    var fresh: Bool?                 // added from a list and not fetched yet: what its feed has at first is not news
    var failures = 0
    var news: [String] = []          // new entries not told yet: kept across a quit, told when the gate opens
    // A page: what to wait for (changes, appears, disappears), its words, how often it is fetched (minutes), until when;
    // its words as last told are kept in a file of its own beside the list (follows-pages/), never inside it.
    var condition: String?
    var words: String?
    var minutes: Int?
    var ends: Date?
    var baseline: String?

    // A feed is fetched by code, which costs no tokens: hourly unless asked otherwise (feeds added by older versions keep their 6 h).
    static let usualFeedHours = 1
    // Feeds have no limit: they cost no tokens, and a noisy one is stopped by the user. The other kinds share `most`
    // (topics and connectors have smaller limits of their own, since they spend tokens).
    static let most = 200, usualHours = 6, longestName = 60, seenKept = 300, titleLongest = 120, newsKept = 10, linkLongest = 200
    static let unreachable = "That address couldn't be reached."      // also told apart in Settings (FollowSheet.swift)
    static let searchTopics = 10     // topics kept, room for the user's own beside the ones given at the start
    static let searchBatch = 5       // looked up in one background session (bridge/follow.mjs), and followed through one connector
    // Given once, to a new user and an existing one alike, so there is news from the first day:
    // ordinary follows, each stopped like any other.
    static let defaultTopics: [(name: String, topic: String)] = [
        ("AI news", "artificial intelligence: new models, products and research"),
        ("Cinema and shows", "new films and series: releases, trailers, festivals"),
        ("Science and space", "science discoveries and space missions"),
        ("Prizes and awards", "prizes and awards such as the Oscars and the Nobel prize"),
        ("Records and curiosities", "new world records and curiosities, such as Guinness World Records")]
    // A lookup is a model's session and costs tokens (10–30k): daily unless asked otherwise, and not more often than this.
    static let usualSearchHours = 24, fewestSearchHours = 6, foundLongest = 200, foundKept = 30, knownTold = 5
    static let factsLongest = 1200   // the helper's cap on a follow event's facts (bridge.mjs)
    // Through a connector: a session too, but small and on what the user named; daily unless asked, hourly at the most often.
    static let usualConnectorHours = 24, fewestConnectorHours = 1

    // A page: an hour unless asked, 15 minutes at the most often; a week unless asked, 30 days at the longest.
    static let usualPageMinutes = 60, fewestPageMinutes = 15, usualPageDays = 7, longestPageDays = 30, pageGiveUpAfter = 5
    static func capped(_ list: [Follow]) -> Int { list.filter { $0.kind != .feed }.count }
    var pageMinutes: Int { max(Self.fewestPageMinutes, minutes ?? Self.usualPageMinutes) }
    func has(_ text: String) -> Bool { text.range(of: words ?? "", options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    var pageTitle: String {
        let page = Watch.pageName(source), w = words ?? ""
        switch condition {
        case "appears": return Language.pick("\"\(w)\" on \(page)", "«\(w)» на \(page)")
        case "disappears": return Language.pick("\"\(w)\" gone from \(page)", "зникнення «\(w)» з \(page)")
        default: return Language.pick("changes on \(page)", "зміни на \(page)")
        }
    }

    static func cleanName(_ s: String) -> String { String(s.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(longestName)) }
}

// One entry of a feed.
struct FeedEntry: Equatable {
    var id: String, title: String, link: String, date: Date?
}

enum Feed {
    // RSS 2.0, RSS 1.0 (RDF) and Atom; nil when the text isn't a feed.
    static func entries(_ xml: String) -> [FeedEntry]? {
        let reader = FeedReader()
        let parser = XMLParser(data: Data(xml.utf8))
        parser.delegate = reader
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), reader.isFeed else { return nil }
        return reader.entries
    }

    // The feed a page names for itself (<link rel="alternate" type="application/rss+xml" href="…">), as a public https address.
    static func discovered(in html: String, page: URL) -> URL? {
        func all(_ pattern: String, in text: String) -> [[String]] {
            let regex = try! NSRegularExpression(pattern: pattern, options: .caseInsensitive), ns = text as NSString
            return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) } }
        }
        for tag in all("<link\\b[^>]*>", in: html).map({ $0[0] }) {
            func attribute(_ name: String) -> String? {
                all("\\b\(name)\\s*=\\s*[\"']([^\"']*)[\"']", in: tag).first.map { $0[1].replacingOccurrences(of: "&amp;", with: "&") }
            }
            guard attribute("rel")?.lowercased().split(separator: " ").contains("alternate") == true,
                  let type = attribute("type")?.lowercased(), type.contains("rss") || type.contains("atom"),
                  let href = attribute("href"), let url = URL(string: href, relativeTo: page)?.absoluteURL,
                  let allowed = Watch.allowedPage(url.absoluteString), sameSite(allowed, page) else { continue }
            return allowed
        }
        return nil
    }

    // The feed must be on the page's own site (the card showed the page): www.youtube.com and youtube.com, blog.x.org and x.org.
    static func sameSite(_ a: URL, _ b: URL) -> Bool {
        func base(_ u: URL) -> String { (u.host ?? "").lowercased().split(separator: ".").suffix(2).joined(separator: ".") }
        return !base(a).isEmpty && base(a) == base(b)
    }
    // An entry's link as given, when it is a plain web address of sensible length; else none.
    static func link(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count <= Follow.linkLongest, let u = URL(string: t), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), u.host != nil, !t.contains(where: \.isWhitespace) else { return "" }
        return t
    }
    // A title (or what a lookup found) as one plain line, capped: it is someone else's text.
    static func plain(_ s: String, longest: Int = Follow.titleLongest) -> String {
        var t = s
        for (entity, char) in ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&nbsp;": " "] { t = t.replacingOccurrences(of: entity, with: char) }
        t = t.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        t = String(t.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
        t = t.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return t.count > longest ? String(t.prefix(longest - 1)) + "…" : t
    }

    static func date(_ s: String) -> Date? {
        let text = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if let d = ISO8601DateFormatter().date(from: text) { return d }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: text) { return d }
        for format in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "dd MMM yyyy HH:mm:ss Z", "dd MMM yyyy HH:mm Z"] {
            let r = DateFormatter(); r.locale = Locale(identifier: "en_US_POSIX"); r.dateFormat = format
            if let d = r.date(from: text) { return d }
        }
        return nil
    }
}

private final class FeedReader: NSObject, XMLParserDelegate {
    var entries: [FeedEntry] = [], isFeed = false
    private var current: [String: String]?, text = "", depth = 0, entryDepth = 0
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        depth += 1
        let local = name.split(separator: ":").last.map(String.init) ?? name
        if depth == 1, ["rss", "feed", "RDF"].contains(local) { isFeed = true }
        if local == "item" || local == "entry" { current = [:]; entryDepth = depth }
        // Only the entry's own fields: not a link inside its <source> or <author>, not media:title.
        if current != nil, depth == entryDepth + 1, local == "link", Self.own(name), let href = attributes["href"], (attributes["rel"] ?? "alternate") == "alternate", current?["link"] == nil { current?["link"] = href }
        text = ""
    }
    // An element of the feed's own vocabulary: no prefix, or Atom's or Dublin Core's (dc:date).
    static func own(_ name: String) -> Bool { !name.contains(":") || name.hasPrefix("atom:") || name.hasPrefix("dc:") }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA block: Data) { text += String(decoding: block, as: UTF8.self) }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let local = name.split(separator: ":").last.map(String.init) ?? name
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if var c = current {
            if depth == entryDepth {
                let link = c["link"] ?? ""
                let id = c["guid"] ?? c["id"] ?? (link.isEmpty ? c["title"] ?? "" : link)
                if !id.isEmpty { entries.append(FeedEntry(id: String(id.prefix(300)), title: Feed.plain(c["title"] ?? c["description"] ?? c["summary"] ?? ""),      // a post (Mastodon, Bluesky) has only its words
                                                           link: Feed.link(link), date: (c["published"] ?? c["pubDate"] ?? c["updated"] ?? c["date"]).flatMap(Feed.date))) }
                current = nil
            } else if depth == entryDepth + 1, Self.own(name), !value.isEmpty, ["title", "link", "guid", "id", "published", "pubDate", "updated", "date", "description", "summary"].contains(local), c[local] == nil {
                c[local] = value; current = c
            }
        }
        text = ""
        depth -= 1
    }
}
