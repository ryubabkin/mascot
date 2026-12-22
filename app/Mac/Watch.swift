// Watch this for me, with no model, surviving a restart: a file arriving in a folder (a download finishing), told once.
// A public web page is followed now (Follows.swift); its helpers stay here, shared with feeds. A page watch of
// an earlier build is read once to move it to the follows.
import Foundation

struct Watch: Equatable, Identifiable, Codable {
    enum Kind: String, Codable { case file, page }
    enum Condition: String, Codable { case changes, appears, disappears }

    var id = UUID()
    var kind: Kind
    var target: String                  // the folder's path, or the page's address
    var condition = Condition.changes
    var words = ""                      // for appears and disappears; for a file, part of its name
    var minutes = 5                     // how often a page is fetched
    var since: Date
    var ends: Date
    var baseline: String?               // a page as it first was
    var failures = 0
    var checked: Date?                  // a page's last look; one due while the Mac was off is looked at once

    static let most = 10, usualLife = 86_400.0, longest = 7 * 86_400.0, fileEvery = 5.0, giveUpAfter = 5
    static let longestPage = 2_000_000

    var title: String {
        if kind == .page {
            let page = Self.pageName(target)
            switch condition {
            case .changes: return Language.pick("changes on \(page)", "зміни на \(page)")
            case .appears: return Language.pick("\"\(words)\" on \(page)", "«\(words)» на \(page)")
            case .disappears: return Language.pick("\"\(words)\" gone from \(page)", "зникнення «\(words)» з \(page)")
            }
        }
        let folder = (target as NSString).lastPathComponent
        return words.isEmpty ? Language.pick("a new file in \(folder)", "новий файл у \(folder)")
                             : Language.pick("a file with \"\(words)\" in \(folder)", "файл із «\(words)» у \(folder)")
    }

    // MARK: Files

    // Names a download has while it is still arriving.
    static let unfinished: Set<String> = ["crdownload", "download", "part", "partial", "tmp", "opdownload"]

    struct Found: Equatable { let name: String; let size: Int; let changed: Date }

    static func list(_ folder: String) -> [Found]? {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .addedToDirectoryDateKey, .contentModificationDateKey, .isRegularFileKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else { return nil }
        return urls.compactMap { url in
            guard let v = try? url.resourceValues(forKeys: keys), v.isRegularFile == true else { return nil }
            // When it arrived, or was last written: a moved file keeps its old writing time.
            let changed = max(v.addedToDirectoryDate ?? .distantPast, v.contentModificationDate ?? .distantPast)
            return Found(name: url.lastPathComponent, size: v.fileSize ?? 0, changed: changed)
        }
    }

    // Files that came after the watch began, are complete by their name and aren't empty.
    func arrivals(_ files: [Found]) -> [Found] {
        files.filter { f in
            f.changed > since && f.size > 0 && !f.name.hasPrefix(".") && !Self.unfinished.contains((f.name as NSString).pathExtension.lowercased())
                && (words.isEmpty || f.name.range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) != nil)
        }
    }

    // MARK: Pages

    // Only a public https page: never this Mac, the home network or a bare address.
    static func allowedPage(_ address: String) -> URL? {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespaces)), url.scheme == "https", url.user == nil, url.password == nil,
              var host = url.host?.lowercased() else { return nil }
        while host.hasSuffix(".") { host.removeLast() }      // "localhost." is localhost
        guard host.contains("."), ![".local", ".localhost", ".internal", ".lan", ".home.arpa"].contains(where: host.hasSuffix),
              host.rangeOfCharacter(from: CharacterSet.letters) != nil, !host.hasPrefix("[") else { return nil }
        return url
    }
    static func pageName(_ address: String) -> String {
        guard let url = URL(string: address), let host = url.host else { return address }
        let path = url.path == "/" ? "" : url.path
        return String((host.replacingOccurrences(of: "www.", with: "") + path).prefix(60))
    }
    // The page's words, line by line, without scripts, styles and tags.
    static func pageText(_ html: String) -> String {
        var s = html
        for pattern in ["(?is)<(script|style|noscript|svg|head)\\b.*?</\\1>", "(?s)<!--.*?-->"] { s = s.replacingOccurrences(of: pattern, with: " ", options: .regularExpression) }
        s = s.replacingOccurrences(of: "(?i)<(br|/p|/div|/li|/h[1-6]|/tr|/article|/section)\\b[^>]*>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        for (entity, char) in ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&nbsp;": " "] { s = s.replacingOccurrences(of: entity, with: char) }
        return s.split(separator: "\n").map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !$0.isEmpty }.joined(separator: "\n")
    }
    // How many lines are new or gone; a clock or a counter that ticks is one line, not a change worth telling.
    static func linesChanged(_ old: String, _ new: String) -> Int {
        let a = Set(old.split(separator: "\n")), b = Set(new.split(separator: "\n"))
        return a.symmetricDifference(b).count
    }
    static let changedLines = 3
    func has(_ text: String) -> Bool { text.range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
}

// A page or feed is fetched only from public https addresses, and a redirect elsewhere (this Mac, the home network,
// plain http) is not followed: the fetch then fails.
// One session for every public fetch (a session keeps its delegate until it is let go, so a new one per fetch would pile up).
extension Model {
    nonisolated static let publicSession: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil; c.httpCookieStorage = nil; c.urlCredentialStorage = nil     // shared, so nothing is kept between fetches
        return URLSession(configuration: c, delegate: PublicRedirects(), delegateQueue: nil)
    }()
    // A public page as it is: no cookies, nothing kept, a short wait; at most `most` bytes.
    nonisolated static func fetchPublic(_ url: URL, most: Int) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpShouldHandleCookies = false
        let (data, response) = try await publicSession.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode), data.count <= most else { throw URLError(.badServerResponse) }
        return data
    }
}
// Only a successfully parsed response establishes a validator. Never persist
// server-supplied tracking values or send them to a redirected resource.
struct FeedValidator {
    let source: URL
    let header: String
    let value: String

    init?(_ response: HTTPURLResponse, source: URL) {
        guard response.url == source, response.statusCode == 200,
              response.value(forHTTPHeaderField: "Cache-Control")?.lowercased().contains("no-store") != true else { return nil }
        self.source = source
        if let tag = response.value(forHTTPHeaderField: "ETag"), tag.utf8.count <= 256,
           tag.range(of: #"^(W/)?"[!#-~]*"$"#, options: .regularExpression) != nil,
           !tag.contains(where: { $0.isNewline }) {
            header = "If-None-Match"; value = tag
        } else if let date = response.value(forHTTPHeaderField: "Last-Modified"), date.utf8.count == 29,
                  date.hasSuffix(" GMT"), date.utf8.allSatisfy({ (32...126).contains($0) }) {
            header = "If-Modified-Since"; value = date
        } else { return nil }
    }
}

final class PublicRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    static let keyHeader = "X-Goog-Api-Key"      // YouTubeList.swift
    static func follows(_ url: URL?) -> Bool { url.flatMap { Watch.allowedPage($0.absoluteString) } != nil }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
        guard Self.follows(request.url) else { return nil }
        var next = request
        next.setValue(nil, forHTTPHeaderField: "If-None-Match")
        next.setValue(nil, forHTTPHeaderField: "If-Modified-Since")
        next.setValue(nil, forHTTPHeaderField: Self.keyHeader)      // the user's key goes to Google's own address only
        return next
    }
}
