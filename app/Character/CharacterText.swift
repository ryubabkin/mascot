// Who a character is: character.md in its folder (where the helper listed it; one that ships is in
// assistant/characters/<id>/). A header of plain facts the app reads (its names, creature, body and voices),
// then its temper, manner and looks in words, which only the session reads (bridge.mjs, characterText). Settings
// keeps what the user changed, header or text, in a copy in their folder; "back to the original" removes the copy.
import Foundation

struct CharacterText: Equatable {
    static let keys = ["name", "nameUk", "creature", "body", "voice", "voiceUk", "temperament"]
    static let longest = 12000
    var header: [String: String] = [:]
    var text = ""

    subscript(_ key: String) -> String {
        get { header[key] ?? "" }
        set { let v = Self.line(newValue, limit: key == "temperament" ? Self.temperamentLimit : 200); header[key] = v.isEmpty ? nil : v }
    }
    // A header value: one line, plain, not too long, nothing that looks like a placeholder or a tag.
    static func line(_ s: String, limit: Int = 200) -> String {
        String(s.split(whereSeparator: \.isNewline).joined(separator: " ").filter { !"{}<>".contains($0) }.trimmingCharacters(in: .whitespaces).prefix(limit))
    }
    static let temperamentLimit = 500
    // The shared instructions and looks always stay outside the editor. Older packs
    // without a temperament bullet start with an empty field.
    var originalTemperament: String {
        let marker = "- **Temperament:**"
        guard let line = text.split(separator: "\n").first(where: { $0.hasPrefix(marker) }) else { return "" }
        return String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
    }
    var temperament: String {
        get { header["temperament"] ?? originalTemperament }
        set {
            let value = Self.line(newValue, limit: Self.temperamentLimit)
            self["temperament"] = value == originalTemperament ? "" : value
        }
    }

    init(header: [String: String] = [:], text: String = "") {
        for (k, v) in header where Self.keys.contains(k) { self[k] = v }
        self.text = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longest))
    }
    // "---", "key: value" lines, "---", then the text. A file with no header is all text.
    init(parsing s: String) {
        let lines = s.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---") else { self.init(text: s); return }
        var header: [String: String] = [:]
        for l in lines[1..<end] { if let colon = l.firstIndex(of: ":") { header[l[..<colon].trimmingCharacters(in: .whitespaces)] = String(l[l.index(after: colon)...]) } }
        self.init(header: header, text: lines[(end + 1)...].joined(separator: "\n"))
    }
    var written: String { "---\n" + Self.keys.map { "\($0): \(self[$0])" }.joined(separator: "\n") + "\n---\n\n" + text + "\n" }

    static func valid(_ id: String) -> Bool {      // ^[a-z][a-z0-9-]{1,29}$, without a regex: asked for on every name lookup
        guard (2...30).contains(id.utf8.count), let first = id.utf8.first, (97...122).contains(first) else { return false }
        return id.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
    }
    static func shippedFile(_ id: String) -> URL? {
        Setup.helperFolder.map { URL(fileURLWithPath: $0).deletingLastPathComponent().appending(path: "assistant/characters/\(id)/character.md") }
    }
    // The user's copy from Settings: apart from every character's folder, so sharing a character never takes it along.
    static func ownFile(_ id: String) -> URL { Setup.profile.file("character-overrides", id) }
    private struct Parsed { let changed: Date; let text: CharacterText }
    nonisolated(unsafe) private static var parsed: [URL:Parsed] = [:]
    private static func read(_ url: URL?) -> CharacterText? {
        guard let url, let stamp = (try? url.resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate else { return nil }
        if let previous = parsed[url], previous.changed == stamp { return previous.text }
        guard let s = try? String(contentsOf:url,encoding:.utf8) else { return nil }
        let result = CharacterText(parsing:s)
        if parsed.count >= 96 { parsed.removeAll() }
        parsed[url] = Parsed(changed: stamp, text: result)
        return result
    }

    // The character's own text, in the folder the helper listed for it (the first place that has the id, so one that
    // ships is never replaced from the user's folder); before any list, one that ships.
    static func original(_ id: String) -> CharacterText? {
        guard valid(id) else { return nil }
        if let folder = CharacterPack.folder(id) { return read(folder.appending(path: "character.md")) }
        return read(shippedFile(id))
    }
    // What the user's copy is laid over: the character's own text, or for one with none, the octopus's words without its body.
    static func base(_ id: String) -> CharacterText? {
        if let c = baseCache[id], Date().timeIntervalSince(c.at) < 2 { return c.text }      // read as often as `of`, kept as long
        let b = uncachedBase(id)
        baseCache[id] = (b, Date())
        return b
    }
    nonisolated(unsafe) private static var baseCache: [String: (text: CharacterText?, at: Date)] = [:]
    private static func uncachedBase(_ id: String) -> CharacterText? {
        if let o = original(id) { return o }
        guard id != "octopus", var o = of("octopus") else { return nil }
        o["creature"] = ""; o["body"] = ""
        return o
    }
    // As it is now: the user's copy holds only what they changed, so what ships later still comes through.
    // Read often (the wake phrase asks for the name), so kept a moment.
    nonisolated(unsafe) private static var cache: [String: (text: CharacterText?, at: Date)] = [:]
    nonisolated(unsafe) static var testing: CharacterText?           // the self-tests' own, never written to disk
    static func of(_ id: String) -> CharacterText? {
        if let c = cache[id], Date().timeIntervalSince(c.at) < 2 { return c.text }      // only a valid id is ever kept
        guard valid(id) else { return nil }
        var t = base(id)
        if let own = read(ownFile(id)) {
            var merged = t ?? CharacterText()
            for (k, v) in own.header { merged[k] = v }
            if !own.text.isEmpty { merged.text = own.text }
            t = merged
        }
        cache[id] = (t, Date())
        return t
    }
    static var chosenId: String { let id = UserDefaults.standard.string(forKey: "character") ?? ""; return valid(id) ? id : "octopus" }
    static var chosen: CharacterText { testing ?? of(chosenId) ?? CharacterText() }
    static func edited(_ id: String) -> Bool { FileManager.default.fileExists(atPath: ownFile(id).path) }

    // Settings: a change goes into the user's copy, which keeps only what differs from the base. False if it couldn't be written.
    @discardableResult static func save(_ id: String, _ change: (inout CharacterText) -> Void) -> Bool {
        guard valid(id) else { return false }
        var t = of(id) ?? CharacterText()
        change(&t)
        t = CharacterText(header: t.header, text: t.text)
        let under = base(id) ?? CharacterText()
        let own = CharacterText(header: t.header.filter { under[$0.key] != $0.value }, text: t.text == under.text ? "" : t.text)
        cache = [:]; baseCache = [:]; parsed = [:]; CharacterPack.reload()      // one with no text of its own leans on the octopus's
        if own == CharacterText() { restore(id); return true }
        do {
            try FileManager.default.createDirectory(at: ownFile(id).deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(own.written.utf8).write(to: ownFile(id), options: .atomic)
            return true
        } catch { return false }
    }
    static func restore(_ id: String) {
        guard valid(id) else { return }
        try? FileManager.default.removeItem(at: ownFile(id))
        cache = [:]; baseCache = [:]; parsed = [:]; CharacterPack.reload()      // one with no text of its own leans on the octopus's
    }
    static func reload() { cache = [:]; baseCache = [:] }

    // Names and voices used to be settings of their own: once, they move into the chosen character's copy.
    static func moveOldSettings() {
        let d = UserDefaults.standard, old = ["assistantName": "name", "assistantNameUk": "nameUk", "voice": "voice", "voiceUk": "voiceUk"]
        let kept = (d.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "") ?? [:]).compactMapValues { $0 as? String }
        let moved = old.compactMap { k, v in kept[k].map { (v, $0) } }.filter { k, v in !line(v).isEmpty && line(v) != chosen[k] }
        guard moved.isEmpty || save(chosenId, { t in for (k, v) in moved { t[k] = v } }) else { return }      // tried again at the next start
        for k in old.keys { d.removeObject(forKey: k) }
    }
}
