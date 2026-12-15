// The Claude Code companion, as the app sees it: small event files written by the hook (see
// bridge/companion.mjs) become "a session is waiting" and "a session finished" alerts. The folder's
// name is shown on the card and never read aloud, because it may name private work.
import Foundation

struct CompanionEvent: Equatable {
    var event: String, session: String, kind: String, project: String
    var app = ""                // the app the session runs in (Terminal, the Claude app...), by its identifier
    var background: Int
    var time: Date

    static let stale = 300.0        // older than this (the app was closed): dropped

    // What a file says. Anything else in it is ignored, and the texts are cut to plain short names.
    init?(_ data: Data, time: Date) {
        guard data.count < 4000, let m = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let event = m["event"] as? String, let session = m["session"] as? String,
              ["UserPromptSubmit", "Stop", "Notification"].contains(event) else { return nil }
        func plain(_ s: String, _ most: Int) -> String {
            String(s.replacingOccurrences(of: "[^\\p{L}\\p{N} ._-]", with: "", options: .regularExpression).prefix(most))
        }
        self.event = event; self.session = plain(session, 60); self.time = time
        kind = plain(m["kind"] as? String ?? "", 40); project = plain(m["project"] as? String ?? "", 40)
        app = (m["app"] as? String ?? "").range(of: "^[A-Za-z0-9.-]{3,100}$", options: .regularExpression) != nil ? m["app"] as! String : ""
        background = (m["background"] as? NSNumber)?.intValue ?? 0
    }

    // The files in the folder, oldest first; each is removed once read.
    static func collect(from folder: URL, now: Date = Date()) -> [CompanionEvent] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { url -> CompanionEvent? in
            defer { try? FileManager.default.removeItem(at: url) }
            let made = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? now
            guard now.timeIntervalSince(made) < stale, let data = try? Data(contentsOf: url) else { return nil }
            return CompanionEvent(data, time: made)
        }.sorted { $0.time < $1.time }
    }
}

// What the hook's events mean. A session waiting for the user is said at once (it can't go on without them). One
// that finished is a fact for its looks, which choose whether and how to tell it; with no look
// to be had, the app says one that ran two minutes or more, as before.
struct Companion {
    static let longReply = 120.0        // with no look: a reply shorter than this isn't announced when it ends
    private var began: [String: Date] = [:]

    enum Change: Equatable {
        case say(Notice)
        case clear(String)          // the session moved on: what was said about its waiting is stale
        case finished(fact: String, notice: Notice?)      // for its looks; the notice only when no look can be had
    }

    mutating func take(_ e: CompanionEvent) -> [Change] {
        let name = e.project.isEmpty ? Language.pick("a session", "сесія") : e.project
        func notice(_ id: String, _ title: String, spoken: String) -> Notice {
            Notice(id: "companion|\(id)|\(e.session)", heading: "Claude Code", title: "\(name): \(title)", detail: "", spokenAs: spoken, app: e.app)
        }
        switch e.event {
        case "UserPromptSubmit":
            began[e.session] = e.time
            if began.count > 50, let oldest = began.min(by: { $0.value < $1.value }) { began[oldest.key] = nil }
            return [.clear(e.session)]
        case "Stop":
            guard e.background == 0 else { return [] }      // only paused: its background work will wake it
            let start = began.removeValue(forKey: e.session)
            var changes: [Change] = [.clear(e.session)]
            let ran = start.map { e.time.timeIntervalSince($0) }
            let fact = "one of the user's Claude Code sessions finished its work" + (ran.map { " after \(max(1, Int(($0 / 60).rounded()))) min" } ?? "")
            changes.append(.finished(fact: fact, notice: (ran ?? 0) < Self.longReply ? nil : notice("done", Language.pick("finished", "завершила роботу"), spoken: Language.pick("One of your Claude Code sessions has finished.", "Одна з ваших сесій Claude Code завершила роботу."))))
            return changes
        case "Notification":
            switch e.kind {
            case "permission_prompt", "elicitation_dialog":
                return [.say(notice("waiting", Language.pick("waiting for you", "чекає на вас"), spoken: Language.pick("A Claude Code session is waiting for you.", "Сесія Claude Code чекає на вас.")))]
            case "agent_completed":
                return [.finished(fact: "a background agent of one of the user's Claude Code sessions finished", notice: notice("done", Language.pick("a background agent finished", "фоновий агент завершив роботу"), spoken: Language.pick("A Claude Code background agent has finished.", "Фоновий агент Claude Code завершив роботу.")))]
            default: return []
            }
        default: return []
        }
    }
}

// Install, Remove and the current state, done by the helper script when the user clicks.
enum CompanionSetup {
    // The real data folder, even under test: the one hook in Claude Code's settings writes there (bridge/companion.mjs).
    static var eventsFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: "\(Setup.dataName)/companion", directoryHint: .isDirectory)
    }

    static func run(_ what: String) async -> (installed: Bool, error: String) {
        let dir = ProcessInfo.processInfo.environment["CA_BRIDGE_DIR"] ?? Bundle.main.object(forInfoDictionaryKey: "CABridgeDir") as? String
        let node = Setup.program("node", key: "node")
        guard let dir, let node else { return (false, "Node or the helper is missing.") }
        let printed: Data = await withCheckedContinuation { done in
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: node)
            p.arguments = [dir + "/companion.mjs", what]
            p.standardOutput = out; p.standardError = FileHandle.nullDevice
            p.terminationHandler = { _ in done.resume(returning: out.fileHandleForReading.readDataToEndOfFile()) }
            do { try p.run() } catch { p.terminationHandler = nil; done.resume(returning: Data()) }
        }
        let m = (try? JSONSerialization.jsonObject(with: printed) as? [String: Any]) ?? [:]
        return (m["installed"] as? Bool ?? false, m["error"] as? String ?? (m.isEmpty ? "It didn't answer." : ""))
    }
}
