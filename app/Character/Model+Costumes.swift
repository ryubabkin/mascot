import Foundation

// Part of the Model (Model.swift): costumes. Things to wear made for it (write_worn, worn_made), kept per character
// in made-worn/ in the user's folder and listed in Settings → Character; what it last wore, put back at start; films
// drawn with a thing removed or renamed forgotten.
@MainActor extension Model {
    // Check the selected calendars again before a change, on a new day or selection,
    // and once a minute while a holiday is known. Never persist event names or calendar IDs.
    func refreshWardrobe(now: Date, force: Bool = false) {
        let day = BoardMemory.dayKey(now), ids = Self.holidayCalendars
        let key = day + "|" + ids.sorted().joined(separator: ",")
        if force || holidays.key != key || (!holidays.names.isEmpty && abs(now.timeIntervalSince(holidayChecked)) >= 60) {
            holidayChecked = now
            let found = holidaysOn?(now, ids)?.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            holidays = (found == nil ? "" : key, ids.isEmpty ? [] : found ?? [])
        }
        let holiday = holidays.names.isEmpty ? "" : "holiday:" + day
        let changed = !wearCharacter.isEmpty && wearCharacter != CharacterPack.chosen.id
        if let pending = wornMaking, changed || (pending.source != "requested" && pending.source != holiday) || now.timeIntervalSince(pending.at) >= Self.wornLost {
            wornMaking = nil
        }
        // Dressed for the weather, it stays so until its look chooses again, or the weather is switched off.
        let weathered = wearSource == "weather" && WeatherCapability.enabled
        if changed || (!wearSource.isEmpty && !weathered && wearSource != "requested" && wearSource != "off:" + day && wearSource != holiday) {
            wearSource = ""; wearCharacter = ""; outfit = Outfit(); wornSince = [:]; tookOff = nil
            if !changed { keepBody() }
        }
    }

    @discardableResult
    func changeWear(_ m: [String: Any], requested: Bool, now: Date) -> [String] {
        guard m["wear"] != nil || m["wearNew"] != nil else { return [] }
        refreshWardrobe(now: now, force: !requested)
        let day = BoardMemory.dayKey(now)
        // Its looks dress it for a holiday or for the weather they were told; the user's own choice stands over both.
        // Taking off what it wore for the weather needs no weather known (offline after a restart).
        let forWeather = !requested && holidays.names.isEmpty
        let onlyTakesOff = wearSource == "weather" && m["wearNew"] == nil
            && (m["wear"] as? [String]).map { Set($0.map { $0.lowercased() }).isSubset(of: outfit.things) } == true
        if !requested {
            guard wearSource != "requested", wearSource != "off:" + day, wornMaking?.source != "requested",
                  !forWeather || onlyTakesOff || (WeatherCapability.enabled && weather != nil) else { return [] }
        }
        let source = requested ? "requested" : forWeather ? "weather" : "holiday:" + day
        wearCharacter = CharacterPack.chosen.id
        if requested || (m["wear"] != nil && m["wearNew"] == nil) { wornMaking = nil }
        var did: [String] = []
        let chosen = (m["wear"] as? [String]).map { Array(Set($0.map { $0.lowercased() })).sorted() }
        if let wear = chosen, Set(wear) != Set(outfit.things) {
            // Facts for its later looks: since when it wears this, and what it took off, when, and whether a shake brought that look.
            let off = outfit.things.filter { !wear.contains($0) }
            if !off.isEmpty { tookOff = (off, now, (m["kinds"] as? [String] ?? []).contains("shook")) }
            wearSource = forWeather && wear.isEmpty ? "" : source
            outfit = Outfit(things: wear); wornSince = Dictionary(uniqueKeysWithValues: wear.map { ($0, wornSince[$0] ?? now) })
            if !requested { keepBody() }
            did.append(wear.isEmpty ? "chose to wear nothing" : "chose to wear \(wear.joined(separator: " and "))")
            record(["event": "look applied", "kind": "wear", "detail": wear.joined(separator: " ")])
        }
        // Something to wear it doesn't have yet (wear="new"): made by the writer, which costs a writer and
        // a critic, paid from the day's allowance of tokens; one at a time, on the cloud.
        if let what = (m["wearNew"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !what.isEmpty {
            if let making = wornMaking, now.timeIntervalSince(making.at) < Self.wornLost { did.append("asked for a new thing to wear while \"\(making.what)\" is still being made; it was left") }
            else if forWeather { did.append("asked for a new thing to wear, which only a holiday or the user can ask for; it was left") }
            else if engine != "cloud" { did.append("asked for a new thing to wear, which can't be made on the local engine") }
            else if requested || mayGoUnasked(now: now) {
                wornId += 1; wornMaking = (wornId, String(what.prefix(120)), now, source)
                send(["type": "write_worn", "unasked": !requested, "id": wornId, "character": CharacterPack.chosen.id, "wanted": String(what.prefix(120)), "wearing": outfit.things])
                wornFor = CharacterPack.chosen.id
                did.append("began having a new thing to wear made: \(what.prefix(120))")
                record(["event": "look applied", "kind": "wear new", "detail": "asked"])
            } else { did.append("asked for a new thing to wear, not made now: \(unaskedHold(now: now) ?? "not now")") }
        }
        // Even choosing the same thing or explicitly removing everything changes ownership.
        if requested, let wear = chosen {
            wearSource = wear.isEmpty ? "off:" + day : source
            keepBody()
        }
        return did
    }

    static let wornLost: TimeInterval = 10 * 60
    func wornMade(_ m: [String: Any], now: Date) {
        Self.madeWornSeen = [:]      // the helper may have kept a new one
        guard let making = wornMaking, m["id"] as? Int == making.id else { return }
        refreshWardrobe(now: now, force: making.source.hasPrefix("holiday:"))
        guard wornMaking != nil else { return }
        wornMaking = nil
        let tokens = (m["tokens"] as? Int ?? 0) + (m["criticTokens"] as? Int ?? 0)
        guard let name = m["name"] as? String, name.range(of: "^[a-z][a-z0-9-]{0,39}$", options: .regularExpression) != nil else {
            record(["event": "worn made", "ok": false, "tokens": tokens]); madeTold("the new thing to wear asked for (\(making.what)) could not be made", now: now); return
        }
        record(["event": "worn made", "ok": true, "tokens": tokens])
        forgetFilms(wearing: name)
        // Made for the character it was then: another chosen since has it among its things, not on.
        guard wornFor == CharacterPack.chosen.id else { madeTold("the new thing to wear asked for is made, kept as \"\(name)\" for the character it was then", now: now); return }
        // What the helper says sits on the same spot comes off: one thing a spot, as it is drawn.
        let off = Set(m["off"] as? [String] ?? [])
        // A new requested piece must not make unrelated holiday or weather clothing permanent.
        let retained = making.source == "requested" && (wearSource.hasPrefix("holiday:") || wearSource == "weather") ? [] : outfit.things
        let wear = Array((retained.filter { $0 != name && !off.contains($0) } + [name]).suffix(3))
        wearSource = making.source
        outfit = Outfit(things: wear); wornSince[name] = now; wornSince = wornSince.filter { wear.contains($0.key) }; keepBody()
        send(["type": "characters"])      // what each character can wear, the new thing among it (a character of the user's own shows only those)
        madeTold("the new thing to wear asked for is made, kept among its things as \"\(name)\", and it has it on", now: now)
    }
    // The things made for a character, as the helper keeps them (player.mjs: made-worn/<character>/<name>.js in the
    // data folder), with what each says it is. Settings lists them; one removed there comes off first and is
    // gone for good: the helper reads the folder each time.
    static func madeWornFolder(_ character: String) -> URL { Setup.profile.file("made-worn", character) }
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
        if outfit.things.contains(name) {
            outfit = Outfit(things: outfit.things.filter { $0 != name })
            if outfit.things.isEmpty { wearSource = "" }
            wornSince[name] = nil; keepBody()
        }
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
        filmCosts = filmCosts.filter { !has($0.key) }; filmStamps = filmStamps.filter { !has($0.key) }
        films = films.filter { !has($0.key) }; filmOrder.removeAll(where: has)
        filmFresh = filmFresh.filter { !has($0) }; filmLooked = filmLooked.filter { !has($0) }; filmAsked = filmAsked.filter { !has($0.value) }
        let cache = filmCache
        if Self.underTest { cache.forget(character:id) }
        else { FilmCache.io.async { cache.forget(character:id) } }
    }
    func forgetFilms(wearing name: String) {
        let has = { (key: String) in key.split(separator: " ").contains(Substring(name)) }
        filmCosts = filmCosts.filter { !has($0.key) }; filmStamps = filmStamps.filter { !has($0.key) }
        films = films.filter { !has($0.key) }; filmOrder.removeAll(where: has)
        filmFresh = filmFresh.filter { !has($0) }; filmLooked = filmLooked.filter { !has($0) }; filmAsked = filmAsked.filter { !has($0.value) }
        let cache = filmCache
        if Self.underTest { cache.forget(wearing:name) }
        else { FilmCache.io.async { cache.forget(wearing:name) } }
    }
    // What it last chose to wear: from the start, also with no looks to be had.
    func restoreWear(now: Date = Date()) {
        guard outfit.things.isEmpty, let kept = keptBody, let wear = kept["wear"] as? [String] else { return }
        guard let source = kept["wearSource"] as? String else { return }
        let day = BoardMemory.dayKey(now)
        if source.hasPrefix("holiday:") { refreshWardrobe(now: now, force: true) }
        guard source == "requested" || (source == "weather" && WeatherCapability.enabled) || (source == "off:" + day && wear.isEmpty)
                || (source == "holiday:" + day && !holidays.names.isEmpty) else { return }
        wearCharacter = CharacterPack.chosen.id
        wearSource = source
        outfit = Outfit(things: wear)
        wornSince = ((kept["wornSince"] as? [String: NSNumber]) ?? [:]).filter { wear.contains($0.key) }.mapValues { Date(timeIntervalSince1970: $0.doubleValue) }
        if let off = kept["tookOff"] as? [String: Any], let things = off["things"] as? [String], let at = off["at"] as? NSNumber {
            tookOff = (things, Date(timeIntervalSince1970: at.doubleValue), off["afterShake"] as? Bool ?? false)
        }
    }
}
