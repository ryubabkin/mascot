// What an address someone pastes turns out to be, for the services that need more than the feed their page names
// (YouTube, Mastodon, Bluesky and GitHub releases name one). A new service that needs its own reading is added here:
// its address, and its entries from what it serves; the checking, the news and Settings are the same for all.
import Foundation

enum FollowSource: Equatable {
    case youtube, telegram(URL)
    case telegramPrivate, reddit, x        // can't be followed: said before anything is fetched

    static func of(_ url: URL) -> FollowSource? {
        let host = (url.host ?? "").lowercased(), path = url.path.split(separator: "/").map(String.init)
        let on = { (site: String) in host == site || host.hasSuffix("." + site) }
        if on("youtube.com") { return .youtube }
        if on("reddit.com") { return .reddit }
        if ["x.com", "twitter.com"].contains(host.replacingOccurrences(of: "^(www|mobile)\\.", with: "", options: .regularExpression)) { return .x }      // not blog.x.com
        guard ["t.me", "telegram.me"].contains(host), let name = path.first == "s" ? path.dropFirst().first : path.first else { return nil }
        // Invitations (t.me/+…, t.me/joinchat/…) and private chats (t.me/c/…) need the user's own account.
        guard name.range(of: "^[A-Za-z][A-Za-z0-9_]{3,31}$", options: .regularExpression) != nil, name != "joinchat" else { return .telegramPrivate }
        return .telegram(URL(string: "https://t.me/s/\(name.lowercased())")!)
    }
    // Why not, for the conversation; nil when it can be followed.
    var refusal: String? {
        switch self {
        case .youtube, .telegram: nil
        case .telegramPrivate: "Only public Telegram channels can be followed, by t.me/name: private chats and invitations need the user's account."
        case .reddit: "Reddit no longer serves its feeds to apps. Follow the topic by search instead, if they want that."
        case .x: "X has no public feed. It can be followed through a connector for X, if the user has added one."
        }
    }
}

// A public channel's page (t.me/s/name) shows its last posts to anyone; it is read as a feed.
enum TelegramPage {
    static func entries(_ html: String) -> [FeedEntry]? {
        let posts = html.components(separatedBy: "tgme_widget_message_wrap").dropFirst().compactMap { post -> FeedEntry? in
            guard let id = first("data-post=\"([A-Za-z0-9_]+/[0-9]+)\"", in: post) else { return nil }
            let words = first("(?s)<div class=\"[^\"]*js-message_text[^\"]*\"[^>]*>(.*?)</div>", in: post) ?? ""
            let line = words.replacingOccurrences(of: "<br ?/?>", with: " ", options: .regularExpression).replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            let title = Feed.plain(numbered(line))
            return FeedEntry(id: id, title: title.isEmpty ? "a post without words" : title, link: "https://t.me/" + id,
                             date: first("<time datetime=\"([^\"]+)\"", in: post).flatMap(Feed.date))
        }
        return posts.isEmpty ? nil : posts.reversed()       // newest first, as in a feed
    }
    static func title(_ html: String) -> String? { first("<meta property=\"og:title\" content=\"([^\"]*)\"", in: html).map(numbered) }

    private static func first(_ pattern: String, in text: String) -> String? {
        let ns = text as NSString
        guard let m = try! NSRegularExpression(pattern: pattern).firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 1))
    }
    // Telegram writes some signs as numbers (&#33;).
    private static func numbered(_ s: String) -> String {
        var t = s
        while let code = first("&#([0-9]{1,7});", in: t) {
            t = t.replacingOccurrences(of: "&#\(code);", with: UInt32(code).flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? " ")
        }
        return t
    }
}

extension Feed {
    // What an address served, as entries: a feed, or a page read as one.
    static func entries(_ text: String, at url: URL) -> [FeedEntry]? {
        if case .telegram? = FollowSource.of(url) { return TelegramPage.entries(text) }
        return entries(text)
    }
    // What it calls itself, for a follow the user gave no name.
    static func title(_ text: String, at url: URL) -> String? {
        if case .telegram? = FollowSource.of(url) { return TelegramPage.title(text).map { plain($0, longest: Follow.longestName) } }
        let head = text.range(of: "<(item|entry)[ >]", options: .regularExpression).map { String(text[..<$0.lowerBound]) } ?? text
        guard let open = head.range(of: "<title[^>]*>", options: .regularExpression), let close = head.range(of: "</title>", range: open.upperBound..<head.endIndex) else { return nil }
        let title = head[open.upperBound..<close.lowerBound].replacingOccurrences(of: "<![CDATA[", with: "").replacingOccurrences(of: "]]>", with: "")
        return plain(title, longest: Follow.longestName)
    }
}
