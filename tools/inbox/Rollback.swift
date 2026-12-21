// Standalone exporter. No default profile, app launch, model or connector.
import Foundation
import Darwin

enum Model {} // Namespace for the public HTTP implementation in Watch.swift.

@main enum Rollback {
    enum Failure: Error { case source(Int), changed, destination, invalid }
    static let fm = FileManager.default
    static func prepare(_ state: URL, _ output: URL, fetch: (URL) async throws -> Data) async throws {
        guard !fm.fileExists(atPath: output.path) else { throw Failure.destination }
        let subscriptions = state.appendingPathComponent("follows.json")
        let inbox = state.appendingPathComponent("facts.json")
        let original = try Data(contentsOf: subscriptions), queue = try Data(contentsOf: inbox)
        var follows = try JSONDecoder().decode([Follow].self, from: original)
        let facts = try JSONDecoder().decode([Fact].self, from: queue)
        guard Set(follows.map(\.id)).count == follows.count,
              Set(facts.map(\.id)).count == facts.count else { throw Failure.invalid }
        for i in follows.indices {
            switch follows[i].kind {
            case .page: continue
            case .search, .connector:
                follows[i].seen = []
            case .feed:
                guard let url = Watch.allowedPage(follows[i].source),
                      let data = try? await fetch(url), data.count <= 3_000_000,
                      let entries = Feed.entries(String(decoding: data, as: UTF8.self)),
                      !entries.isEmpty || follows[i].seen.isEmpty else { throw Failure.source(i + 1) }
                follows[i].seen = entries.map(\.id)
                follows[i].checked = Date()
                follows[i].failures = 0
            }
            follows[i].fingerprinted = nil
        }
        let now = Date()
        let kept = facts.filter { item in
            guard item.archivedAt == nil else { return false }
            if item.told == nil { return true }
            // Keep active recurring reminders and recent keyed suppression records.
            return (item.recurs && !item.expired(now)) ||
                (item.key != nil && item.told.map { now.timeIntervalSince($0) < Fact.historyWindow } == true)
        }
        let staging = output.deletingLastPathComponent().appendingPathComponent(".rollback-" + UUID().uuidString)
        try fm.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: staging) }
        try JSONEncoder().encode(follows).write(to: staging.appendingPathComponent("follows.json"))
        try JSONEncoder().encode(kept).write(to: staging.appendingPathComponent("facts.json"))
        guard try Data(contentsOf: subscriptions) == original,
              try Data(contentsOf: inbox) == queue else { throw Failure.changed }
        guard renamex_np(staging.path, output.path, UInt32(RENAME_EXCL)) == 0 else { throw Failure.destination }
    }

    static func warn(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }
    static func main() async {
        let args = CommandLine.arguments
        do {
            if args.count == 2 && args[1] == "--selftest" { try await test(); return }
            guard args.count == 4, args[1] == "--refresh-stopped-state" else {
                warn("Usage: rollback.sh --refresh-stopped-state STATE_DIRECTORY NEW_DIRECTORY")
                exit(2)
            }
            warn("Offline gap possible. Updates since the last poll become baseline and may never be announced. Topic and connector results may repeat. Older Buddy versions can retain readable IDs beyond 48 hours.")
            try await prepare(URL(fileURLWithPath: args[2]), URL(fileURLWithPath: args[3])) { url in
                let (data, response) = try await Model.publicSession.data(from: url)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.invalid }
                return data
            }
            print("Prepared both files. Original profile unchanged.")
            return
        } catch Failure.source(let index) {
            warn("Cannot rebuild subscription #\(index). Check connectivity and retry with all feeds available. No rollback published.")
        } catch Failure.changed {
            warn("Profile changed. Quit Buddy and retry. No rollback published.")
        } catch {
            warn("Rollback failed. Check both input files and use a new destination.")
        }
        exit(1)
    }
}

extension Rollback {
    static func test() async throws {
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let out = root.appendingPathComponent("export")
        let subscriptions = root.appendingPathComponent("follows.json")
        let queue = root.appendingPathComponent("facts.json")
        let now = Date(), old = now.addingTimeInterval(-300_000)
        var sources = [Follow.Kind.feed, .feed, .search, .connector, .page].enumerated().map { i, kind in
            Follow(name: "item", kind: kind, source: "https://example.org/\(i)", found: old, seen: ["expired"])
        }
        for i in sources.indices { sources[i].migrateSeen() }
        let pending = Fact(n: 1, category: "feed", source: "item", text: "unheard", added: old,
                           followID: sources[0].id, entryID: sources[0].fingerprint("current"))
        let reminder = Fact(n: 2, category: "sticker due", source: "board", text: "later", added: now,
                            told: now, postponedUntil: now.addingTimeInterval(300))
        let delivered = Fact(n: 3, category: "topic", source: "item", text: "gone", added: old, told: old, key: "gone")
        let archived = Fact(n: 4, category: "feed", source: "item", text: "hidden", added: old, archivedAt: now)
        let original = try JSONEncoder().encode(sources)
        let facts = try JSONEncoder().encode([pending, reminder, delivered, archived])
        try original.write(to: subscriptions)
        try facts.write(to: queue)
        let rss = Data("<rss><channel><item><guid>current</guid><title>A</title></item></channel></rss>".utf8)
        let atom = Data("<feed><entry><id>other</id><title>B</title></entry></feed>".utf8)
        for bad in [nil, Data("invalid".utf8), Data("<rss><channel/></rss>".utf8)] {
            do {
                try await prepare(root, out) { url in
                    if url.lastPathComponent == "0" { return rss }
                    guard let bad else { throw URLError(.notConnectedToInternet) }
                    return bad
                }
                throw Failure.invalid
            } catch Failure.source(2) {}
            guard !fm.fileExists(atPath: out.path), try Data(contentsOf: queue) == facts else { throw Failure.invalid }
        }
        do {
            try await prepare(root, out) { _ in try Data("[]".utf8).write(to: queue); return rss }
            throw Failure.invalid
        } catch Failure.changed {}
        guard !fm.fileExists(atPath: out.path) else { throw Failure.invalid }
        try facts.write(to: queue)
        var requests = [String]()
        try await prepare(root, out) { url in
            requests.append(url.lastPathComponent)
            return url.lastPathComponent == "0" ? rss : atom
        }
        do {
            try await prepare(root, out) { _ in throw Failure.invalid }
            throw Failure.invalid
        } catch Failure.destination {}
        let result = try JSONDecoder().decode([Follow].self, from: Data(contentsOf: out.appendingPathComponent("follows.json")))
        let kept = try JSONDecoder().decode([Fact].self, from: Data(contentsOf: out.appendingPathComponent("facts.json")))
        guard requests == ["0", "1"], result.map(\.id) == sources.map(\.id),
              result.map(\.seen) == [["current"], ["other"], [], [], ["expired"]],
              result.allSatisfy({ $0.fingerprinted == nil }), result[2].found == old, result[4] == sources[4],
              kept == [pending, reminder], try Data(contentsOf: queue) == facts,
              try Data(contentsOf: subscriptions) == original else { throw Failure.invalid }
        for path in [out, out.appendingPathComponent("facts.json"), out.appendingPathComponent("follows.json")] {
            guard let mode = try fm.attributesOfItem(atPath: path.path)[.posixPermissions] as? Int,
                  mode & 0o077 == 0 else { throw Failure.invalid }
        }
        print("Rollback passed: fresh RSS and Atom, private paired export, pending and recurring items, expiry, offline, malformed, empty, concurrent edits and overwrite refusal.")
    }
}
