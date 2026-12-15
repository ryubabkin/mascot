import Foundation

// Part of the Model (Model.swift): costumes. Things to wear made for it (write_worn, worn_made), kept per character
// in made-worn/ in the user's folder and listed in Settings → Scenes; what it last wore, put back at start; films
// drawn with a thing removed or renamed forgotten.
@MainActor extension Model {
    // A thing to wear made for it (worn_made): kept by the helper among its things for good, and put on at once in place
    // of what it wore on the same spot (the player draws one thing a spot). One the helper never answers is given up.
    static let wornLost: TimeInterval = 10 * 60
    func wornMade(_ m: [String: Any], now: Date) {
        Self.madeWornSeen = [:]      // the helper may have kept a new one
        guard let making = wornMaking, m["id"] as? Int == making.id else { return }
        wornMaking = nil
        let tokens = (m["tokens"] as? Int ?? 0) + (m["criticTokens"] as? Int ?? 0)
        guard let name = m["name"] as? String, name.range(of: "^[a-z][a-z0-9-]{0,39}$", options: .regularExpression) != nil else {
            record(["event": "worn made", "ok": false, "tokens": tokens]); madeTold("the new thing to wear asked for at a look (\(making.what)) could not be made", now: now); return
        }
        record(["event": "worn made", "ok": true, "tokens": tokens])
        forgetFilms(wearing: name)
        // Made for the character it was then: another chosen since has it among its things, not on.
        guard wornFor == CharacterPack.chosen.id else { madeTold("the new thing to wear asked for at a look is made, kept as \"\(name)\" for the character it was then", now: now); return }
        // What the helper says sits on the same spot comes off: one thing a spot, as it is drawn.
        let off = Set(m["off"] as? [String] ?? [])
        let wear = Array((outfit.things.filter { $0 != name && !off.contains($0) } + [name]).suffix(3))
        outfit = Outfit(things: wear); wornSince[name] = now; wornSince = wornSince.filter { wear.contains($0.key) }; keepBody()
        send(["type": "characters"])      // what each character can wear, the new thing among it (a character of the user's own shows only those)
        madeTold("the new thing to wear asked for at a look is made, kept among its things as \"\(name)\", and it has it on", now: now)
    }
    // The things made for a character, as the helper keeps them (player.mjs: made-worn/<character>/<name>.js in the
    // data folder), with what each says it is. Settings lists them; one removed there comes off first and is
    // gone for good: the helper reads the folder each time.
    static func madeWornFolder(_ character: String) -> URL { Setup.userFolder.appending(path: "made-worn/\(character)", directoryHint: .isDirectory) }
    // Read on every redraw of Settings (up to 100 files): kept a moment, as the character's text is.
    nonisolated(unsafe) static var madeWornSeen: [String: (list: [(name: String, about: String)], at: Date)] = [:]
    static func madeWorn(_ character: String) -> [(name: String, about: String)] {
        if let seen = madeWornSeen[character], Date().timeIntervalSince(seen.at) < 2 { return seen.list }
        let list = readMadeWorn(character)
        madeWornSeen[character] = (list, Date())
        return list
    }
    private static func readMadeWorn(_ character: String) -> [(name: String, about: String)] {
        guard CharacterText.valid(character),
              let files = try? FileManager.default.contentsOfDirectory(atPath: madeWornFolder(character).path) else { return [] }
        let names = files.filter { $0.hasSuffix(".js") }.map { String($0.dropLast(3)) }.filter { $0.range(of: "^[a-zA-Z][a-zA-Z0-9-]{0,39}$", options: .regularExpression) != nil }.sorted()
        let aboutLine = try? NSRegularExpression(pattern: "\\babout\\s*:\\s*\"([^\"\\n]{1,120})\"")
        return names.prefix(100).map { name in
            let text = (try? String(contentsOf: madeWornFolder(character).appending(path: "\(name).js"), encoding: .utf8)) ?? ""
            let found = aboutLine?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)).flatMap { Range($0.range(at: 1), in: text) }.map { String(text[$0]) }
            return (name, CharacterPack.plain(found, 120))
        }
    }
    @discardableResult
    func removeWorn(_ name: String) -> Bool {
        let character = CharacterPack.chosen.id
        guard Self.madeWorn(character).contains(where: { $0.name == name }),
              (try? FileManager.default.removeItem(at: Self.madeWornFolder(character).appending(path: "\(name).js"))) != nil else { return false }
        Self.madeWornSeen = [:]
        if outfit.things.contains(name) { outfit = Outfit(things: outfit.things.filter { $0 != name }); wornSince[name] = nil; keepBody() }
        forgetFilms(wearing: name)
        record(["event": "worn removed"])
        send(["type": "characters"])
        objectWillChange.send()
        return true
    }
    // Films drawn with a thing of this name, here and on disk, and any on their way: a thing removed, or a new one under
    // a name freed earlier, is never shown as the old one.
    func forgetFilms(of id: String) {
        let has = { (key: String) in key.hasPrefix(id + "/") }
        films = films.filter { !has($0.key) }; filmOrder.removeAll(where: has)
        filmFresh = filmFresh.filter { !has($0) }; filmLooked = filmLooked.filter { !has($0) }; filmAsked = filmAsked.filter { !has($0.value) }
        filmCache.forget(character: id)
    }
    func forgetFilms(wearing name: String) {
        let has = { (key: String) in key.split(separator: " ").contains(Substring(name)) }
        films = films.filter { !has($0.key) }; filmOrder.removeAll(where: has)
        filmFresh = filmFresh.filter { !has($0) }; filmLooked = filmLooked.filter { !has($0) }; filmAsked = filmAsked.filter { !has($0.value) }
        filmCache.forget(wearing: name)
    }
    // What it last chose to wear: from the start, also with no looks to be had.
    func restoreWear() {
        guard outfit.things.isEmpty, let kept = keptBody, let wear = kept["wear"] as? [String] else { return }
        outfit = Outfit(things: wear)
        wornSince = ((kept["wornSince"] as? [String: NSNumber]) ?? [:]).filter { wear.contains($0.key) }.mapValues { Date(timeIntervalSince1970: $0.doubleValue) }
        if let off = kept["tookOff"] as? [String: Any], let things = off["things"] as? [String], let at = off["at"] as? NSNumber {
            tookOff = (things, Date(timeIntervalSince1970: at.doubleValue), off["afterShake"] as? Bool ?? false)
        }
    }
}
