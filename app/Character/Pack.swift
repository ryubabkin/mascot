// The characters. Each is a folder of scripts the helper draws (assistant/characters/<id>/, the user's own folders,
// and those put in place in the app's data folder): its body, its scenes, what it wears, and who it is in words
// (character.md). The helper lists them all (the "characters" message); here is only what the app needs to offer
// one and to talk about it: its id, its title in the picker, a few words on its body for the instructions, and, for
// one put in the data folder, which scenes and things to wear it has. "octopus" is the default.
import SwiftUI

struct SceneSaid: Equatable {
    var name: String, about: String, when: [String], seconds: Double
    var moment = ""             // for a scene the app calls by name: when it is shown, in the contract's words (required.json)
    // From the helper's list: plain words only, known tags only, a sensible length.
    init?(_ j: [String: Any]) {
        guard let name = j["name"] as? String, name.range(of: "^[a-zA-Z][a-zA-Z0-9-]{0,39}$", options: .regularExpression) != nil else { return nil }
        let plain = CharacterPack.plain
        let tags = plain(j["when"], 60).lowercased().split(whereSeparator: { " ,;".contains($0) }).map(String.init).filter { Repertoire.tags.contains($0) && $0 != "any" }
        let seconds = (j["seconds"] as? NSNumber)?.doubleValue ?? 0
        self.name = name; about = plain(j["about"], 200); moment = plain(j["moment"], 200); when = tags.isEmpty ? ["any"] : Array(tags.prefix(3)); self.seconds = seconds >= 1 && seconds <= 12 ? seconds : 0
    }
}

struct CharacterPack: Equatable, Identifiable {
    var id: String, name: String, nameUk: String
    var creature: String, bodyText: String               // for the instructions
    // One the user made: the scenes it has (it may lack some pastimes) and what it has a script to wear. Nil for
    // those that ship, which have every mood.
    var scripted: Set<String>? = nil
    var wornScripts: Set<String> = []
    // What each of its scenes says about itself (the helper reads it from the scene scripts): what it shows,
    // when it fits, how long it is.
    var said: [String: SceneSaid] = [:]
    // Every scene it has, also those the user took out in Settings (said leaves those out): the Scenes tab lists them.
    var listed: [String: SceneSaid] = [:]
    // Its pastimes: every scene it has that the app doesn't call by name. A new scene script is a new pastime.
    var pastimes: [SceneSaid] { said.values.filter { Mood(rawValue: $0.name) == nil && $0.seconds > 0 }.sorted { $0.name < $1.name } }
    func pastime(_ name: String) -> SceneSaid? { said[name].flatMap { Mood(rawValue: $0.name) == nil && $0.seconds > 0 ? $0 : nil } }
    // A scene by the name the assistant wrote: its names arrive in small letters, a scene's own may have capitals (jumpRope).
    func sceneName(_ written: String) -> String {
        let n = written.lowercased()
        return said[n] != nil ? n : said.keys.first { $0.lowercased() == n } ?? n
    }
    var rawValue: String { id }
    var shown: String { Language.pick(name, nameUk) }

    static func == (a: CharacterPack, b: CharacterPack) -> Bool { a.id == b.id }

    static let defaultId = "octopus"
    // Before the helper has listed any (the very first start): the octopus, as its text has it.
    static let fallback = CharacterPack(id: defaultId, name: "Octopus", nameUk: "Восьминіг", creature: "octopus", bodyText: "a small round creature")

    // The window asks for the chosen one many times a second, so the list is read only now and then.
    // The helper's list is parsed again only when its file changed (or reload() was called); what each character's
    // text says is applied anew each time.
    nonisolated(unsafe) private static var cache: (packs: [CharacterPack], looked: Date)?
    nonisolated(unsafe) private static var parsed: (changed: Date?, packs: [CharacterPack])?
    nonisolated(unsafe) static var reads = 0, parses = 0    // for tests
    static func reload() { cache = nil; parsed = nil }      // CharacterText.save calls it too
    static func expire() { cache = nil }                    // for tests: as two seconds having passed
    static var all: [CharacterPack] {
        let now = Date()
        if let cache, now.timeIntervalSince(cache.looked) < 2 { return cache.packs }
        reads += 1
        let changed = (try? FileManager.default.attributesOfItem(atPath: scriptedFile.path))?[.modificationDate] as? Date
        if parsed == nil || parsed?.changed != changed {
            parses += 1
            let listed = listedCharacters()
            let packs = listedPacks(listed)
            parsed = (changed, packs.isEmpty ? [fallback] : packs)
        }
        let packs = (parsed?.packs ?? []).map(described).map { p in
            var p = p, out = removed(p.id); p.listed = p.said
            out = out.filter(mayRemove); if !out.isEmpty { p.said = p.said.filter { !out.contains($0.key) } }
            return p
        }
        cache = (packs, now)
        return packs
    }
    // Its creature and body for the instructions come from its character text, when it has them.
    static func described(_ p: CharacterPack) -> CharacterPack {
        guard let t = CharacterText.of(p.id) else { return p }
        var p = p
        if !t["creature"].isEmpty { p.creature = t["creature"] }
        if !t["body"].isEmpty { p.bodyText = t["body"] }
        return p
    }
    // Every character, as the helper last listed them: kept in a file, so the chosen one is known at once at the next start.
    static var scriptedFile: URL { Setup.profile.file("scripted-characters.json") }
    static func listedCharacters() -> [[String: Any]] {
        guard let data = try? Data(contentsOf: scriptedFile), let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return Array(list.prefix(22))
    }
    // Plain words only, at most `most` characters, from the helper's list. The set is made once: made for every letter,
    // it took a third of the main thread, as the list is read again every two seconds.
    private static let plainLetters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " ,.;:'()-"))
    static func plain(_ s: Any?, _ most: Int) -> String {
        var kept = String.UnicodeScalarView()
        kept.append(contentsOf: ((s as? String) ?? "").unicodeScalars.filter { plainLetters.contains($0) })
        return String(String(kept).trimmingCharacters(in: .whitespaces).prefix(most))
    }
    static func said(in j: [String: Any]?) -> [String: SceneSaid] {
        Dictionary(((j?["said"] as? [[String: Any]]) ?? []).prefix(300).compactMap { SceneSaid($0) }.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
    }
    // One put in the data folder ("own") may lack some pastimes: it knows which scenes and things to wear it has. Those
    // that ship or come from the user's own folders have every mood. Its creature and body come from its text (described).
    static func listedPacks(_ list: [[String: Any]] = listedCharacters()) -> [CharacterPack] {
        var seen = Set<String>()
        return list.compactMap { j in
            guard let id = j["id"] as? String, CharacterText.valid(id), seen.insert(id).inserted else { return nil }
            let scenes = j["scenes"] as? [String] ?? []
            let title = plain(j["title"], 30), titleUk = plain(j["titleUk"], 30), about = plain(j["about"], 200), shipped = j["shipped"] as? Bool == true
            return CharacterPack(id: id, name: title.isEmpty ? id : title, nameUk: titleUk.isEmpty ? (title.isEmpty ? id : title) : titleUk, creature: "creature",
                                 bodyText: about.isEmpty ? "a small pixel creature" : about, scripted: shipped ? nil : Set(scenes.prefix(200)),
                                 wornScripts: Set((j["worn"] as? [String] ?? []).prefix(20)), said: said(in: j))
        }
    }
    // Where its folder is, as the helper listed it: its text (character.md) is read from there.
    static func folder(_ id: String) -> URL? {
        guard let f = listedCharacters().first(where: { $0["id"] as? String == id })?["folder"] as? String, f.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: f, isDirectory: true)
    }
    static func setScripted(_ list: [[String: Any]]) {
        if let data = try? JSONSerialization.data(withJSONObject: list) { Store.write(data, to: scriptedFile) }
        reload()
    }
    static func named(_ id: String) -> CharacterPack? { all.first { $0.id == id } }

    // Scenes the user took out in Settings, by character: it no longer plays them, and the conversation isn't told of
    // them. A mood the app needs (required.json) can't be taken out, nor a scene the app shows by name for a moment of
    // its own; the scenes it made itself are in its sketchbook, taken out there.
    static let shownByApp: [String: (en: String, uk: String)] = ["urgent": ("shown for an urgent warning", "показується з терміновим попередженням")]
    static func mayRemove(_ name: String) -> Bool { Mood(rawValue: name) == nil && shownByApp[name] == nil }
    static var removedFile: URL { Setup.profile.file("removed-scenes.json") }
    nonisolated(unsafe) private static var removedRead: (folder: URL, list: [String: [String]])?
    static func removed(_ id: String) -> Set<String> {
        if removedRead?.folder != removedFile {
            let data = try? Data(contentsOf: removedFile), list = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: [String]] } ?? [:]
            removedRead = (removedFile, list)
        }
        return Set(removedRead?.list[id] ?? [])
    }
    // Takes a scene out, or puts it back; false for one that can't be taken out.
    @discardableResult static func setRemoved(_ name: String, of id: String, _ out: Bool) -> Bool {
        guard mayRemove(name) || !out else { return false }
        _ = removed(id); var list = removedRead?.list ?? [:]
        var names = Set(list[id] ?? []); if out { names.insert(name) } else { names.remove(name) }
        list[id] = names.isEmpty ? nil : names.sorted()
        if let data = try? JSONSerialization.data(withJSONObject: list, options: .sortedKeys) { Store.write(data, to: removedFile) }
        removedRead = (removedFile, list); cache = nil
        return true
    }
    // The default is the octopus as listed (with what its scenes say), else the first listed.
    static var chosen: CharacterPack { named(UserDefaults.standard.string(forKey: "character") ?? "") ?? named(defaultId) ?? all.first ?? fallback }
}
