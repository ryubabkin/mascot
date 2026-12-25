import SwiftUI
import AppKit
import Combine
import WebKit
import EventKit

// Self-tests (The character: moods, outfits, movements and the repertoire). Each is started by its own flag; see SelfTests.run.

// What the helper lists for the characters that ship: each folder in assistant/characters with its manifest, in
// the helper's order, with no scenes said (a test that needs some gives them).
@MainActor func shippedListed() -> [[String: Any]] {
    guard let h = Setup.helperFolder else { return [] }
    let root = URL(fileURLWithPath: h).deletingLastPathComponent().appending(path: "assistant/characters")
    return ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []).sorted().compactMap { id in
        guard CharacterText.valid(id), let d = try? Data(contentsOf: root.appending(path: "\(id)/character.json")),
              let m = try? JSONSerialization.jsonObject(with: d) as? [String: Any], m["id"] as? String == id else { return nil }
        return ["id": id, "own": false, "shipped": true, "folder": root.appending(path: id).path, "title": m["title"] as? String ?? id, "titleUk": m["titleUk"] as? String ?? id, "scenes": [String](), "said": [[String: Any]]()]
    }
}
// What the helper would list, with a few of the octopus's scenes as each says of itself. The app has no list of
// pastimes of its own, so a test that needs some gives them this way.
@MainActor func giveTestPastimes() {
    func s(_ name: String, _ about: String, _ when: String, _ seconds: Double) -> [String: Any] { ["name": name, "about": about, "when": when, "seconds": seconds] }
    CharacterPack.setScripted(shippedListed().filter { $0["id"] as? String != "octopus" } + [["id": "octopus", "own": false, "shipped": true, "folder": shippedListed().first { $0["id"] as? String == "octopus" }?["folder"] ?? "", "title": "Octopus", "titleUk": "Восьминіг", "said": [s("idle", "stands by", "", 8), ["name": "petted", "about": "melts under a stroking hand", "when": "", "seconds": 4, "moment": "the user strokes or praises it: it enjoys it"], s("thinking", "thinks hard", "", 8), s("juggling", "juggles three balls", "", 7), s("tea", "drinks a cup of tea", "any", 8),
        s("kite", "flies a kite", "", 9), s("coffee", "sips a coffee", "", 8), s("snowman", "builds a snowman", "cold", 9), s("stargazing", "looks at the stars", "night", 10), s("sandcastle", "builds a sand castle", "hot", 9),
        s("puddle", "jumps in a puddle", "rain", 7), s("glasses", "polishes its sunglasses", "sunny", 7), s("broken", "has no length", "", 0), s("../x", "bad name", "", 5)]]])
}
@MainActor extension SelfTests {
    // "--selftest-character": its looks around and how their answers are applied, a stroke, dizziness and dressing up.
    static func character(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-character" {
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "followUp": 60.0, "screenshotOffers": false, "selectedText": false, "dueAlerts": false, "whisper": false,
                    "weatherLooks": false, "city": "Lviv"], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                var cal = Calendar(identifier: .gregorian); cal.timeZone = .current
                func date(_ month: Int, _ hour: Int, _ second: Double = 0) -> Date { cal.date(from: DateComponents(year: 2027, month: month, day: 10, hour: hour))!.addingTimeInterval(second) }
                // Character packs: the octopus unless the Settings switch says otherwise.
                let saved = UserDefaults.standard.string(forKey: "character")
                defer { UserDefaults.standard.set(saved, forKey: "character") }
                UserDefaults.standard.removeObject(forKey: "character"); let byDefault = CharacterPack.chosen
                UserDefaults.standard.set("alpaca", forKey: "character"); let chosen = CharacterPack.chosen
                UserDefaults.standard.set("nonsense", forKey: "character"); let unknown = CharacterPack.chosen
                check("character: the octopus by default, another when chosen, and an unknown name is the octopus", byDefault.id == "octopus" && chosen.id == "alpaca" && unknown.id == "octopus" && Prefs.defaults["character"] as? String == "octopus")
                let listed = shippedListed().compactMap { $0["id"] as? String }
                check("characters: every one the helper lists is offered, in its order, and none that ships is one of the user's own", CharacterPack.all.map(\.id) == listed && listed.contains("octopus")
                      && CharacterPack.all.allSatisfy { $0.scripted == nil })
                UserDefaults.standard.set("alpaca", forKey: "character")
                let alpaca = CharacterPack.chosen
                check("characters: its title is its manifest's, and its creature and body come from its text", alpaca.id == "alpaca" && alpaca.name == "Alpaca" && alpaca.nameUk == "Альпака"
                      && alpaca.creature == "alpaca" && alpaca.bodyText.contains("no arms"))
                // The helper's list in plain words; read every two seconds, so it must be quick (it once took a third of the main thread).
                do {
                    let kept = CharacterPack.plain("  Juggles *three* {red} balls, «fast»; ok  ", 30)
                    let scene: [String: Any] = ["name": "juggling", "about": String(repeating: "juggles three red balls; ", count: 8), "moment": String(repeating: "when it is happy, ", count: 11), "when": "happy", "seconds": 4]
                    let list = Array(repeating: scene, count: 300).enumerated().map { i, s in var s = s; s["name"] = "scene\(i)"; return s }
                    var said: [String: SceneSaid] = [:]
                    let took = ContinuousClock().measure { said = CharacterPack.said(in: ["said": list]) }
                    check("characters: the list's words are kept plain, trimmed and short", kept == "Juggles three red balls, fast;" && CharacterPack.plain(" a b ", 9) == "a b" && said.count == 300)
                    check("characters: 300 scenes are read in under 0.3 s", took < .milliseconds(300))
                }
                // Another character chosen: what the old one played or was about to play doesn't carry over.
                do {
                    let m = Model(); m.testSend = { _ in }
                    m.drift = ["juggling"]; m.pastime = ("juggling", Date(), Date().addingTimeInterval(30)); m.askedMood = (.pastime, "juggling", Date(), Date().addingTimeInterval(30))
                    m.characterChanged()
                    check("character switch: the old character's pastime, drift and asked scene are dropped", m.drift == nil && m.pastime == nil && m.askedMood == nil && m.performance == nil
                          && !FileManager.default.fileExists(atPath: Model.bodyFile.path))
                    let c = Model(); c.testSend = { _ in }
                    c.text = "I shook my wool."; c.lookDone = ["you said something"]; c.privateTalk = true; c.typed = "a draft"; c.heldUnasked = ["a sticker came due"]
                    c.facts = [Fact(n: 1, category: "feed", source: "Blog", text: "A post", added: Date())]
                    c.characterChanged()
                    check("character switch: the conversation starts anew; news, held reminders and what is being typed stay",
                          c.text.isEmpty && c.lookDone.isEmpty && !c.privateTalk && c.startedFresh.contains("another character")
                          && c.typed == "a draft" && c.heldUnasked.count == 1 && c.facts.count == 1)
                    c.busy = true; c.requestPrivate = true; c.characterChanged()
                    check("character switch: a private request under way keeps the new conversation private", c.privateTalk)
                }
                // A start of the app clears the day's count of look tokens.
                do {
                    try? FileManager.default.createDirectory(at: Setup.userFolder, withIntermediateDirectories: true)
                    try? Data(#"{"day":"2027-01-10","tokens":600000}"#.utf8).write(to: Model.lookCount)
                    let there = FileManager.default.fileExists(atPath: Model.lookCount.path)
                    Model.freshLimits()
                    check("start: the day's look count is cleared", there && !FileManager.default.fileExists(atPath: Model.lookCount.path))
                }
                // A restart carries on as the last look left the body, also when no look can be had (the day's allowance spent).
                do {
                    UserDefaults.standard.set("octopus", forKey: "character")
                    let before = Model(); before.testSend = { _ in }
                    before.applyLook(["type": "looked", "id": 1, "kinds": ["own"], "then": ["knitting", "book"], "rest": 90])
                    let after = Model(); after.testSend = { _ in }
                    let fresh = after.drift == nil; after.restoreBody()
                    UserDefaults.standard.set("alpaca", forKey: "character")
                    let other = Model(); other.testSend = { _ in }; other.restoreBody()
                    check("restart: the body's last choice is kept, for the same character only", fresh && after.drift == ["knitting", "book"] && after.driftRest == 90 && other.drift == nil)
                    other.characterChanged()
                    UserDefaults.standard.set("octopus", forKey: "character")
                    let switched = Model(); switched.testSend = { _ in }; switched.restoreBody()
                    check("restart: a character switch forgets the kept choice", switched.drift == nil)
                    let out = Model(); out.testSend = { _ in }; out.aroundId = 4
                    out.characterChanged(); out.applyLook(["type": "looked", "id": 4, "kinds": ["own"], "then": ["knitting"], "rest": 30])
                    check("character switch: a look still out for the old character changes nothing", out.drift == nil)
                    // Its tokens are spent: an answer that comes while a newer look is out is applied all the same.
                    let ahead = Model(); ahead.testSend = { _ in }; ahead.aroundId = 6
                    ahead.applyLook(["type": "looked", "id": 5, "kinds": ["own"], "then": ["knitting"], "rest": 30])
                    check("look answer: one answered while a newer look is out is applied, not thrown away", ahead.drift == ["knitting"] && ahead.lookApplied == 5)
                }
                // The chosen character is asked for about 40 times a second: the folder is read once, and again only after a change.
                CharacterPack.reload(); let reads = CharacterPack.reads
                for _ in 0..<1000 { _ = CharacterPack.chosen }
                let once = CharacterPack.reads - reads == 1
                check("character: the list is read once for many looks", once)
                let parses = CharacterPack.parses; CharacterPack.expire(); _ = CharacterPack.chosen
                let unchanged = CharacterPack.parses == parses
                CharacterPack.setScripted(CharacterPack.listedCharacters()); _ = CharacterPack.chosen
                check("character: after two seconds the helper's list is parsed again only if it changed", unchanged && CharacterPack.parses == parses + 1)
                do {    // Yes and no are scenes every character has, and none can be taken out
                    // That each character has them is test-player's (every required scene, for every shipped character).
                    check("yes and no: nodding and head-shake are the app's own scenes, so neither can be removed",
                          Mood(rawValue: "nodding") != nil && Mood(rawValue: "head-shake") != nil && !CharacterPack.mayRemove("nodding") && !CharacterPack.mayRemove("head-shake"))
                }
                do {    // In idle its eyes turn towards the pointer, as a film of its own
                    var sent: [[String: Any]] = []; let e = Model(); e.testSend = { sent.append($0) }
                    e.creatureFrame = { CGRect(x: 500, y: 500, width: 160, height: 180) }
                    var at = CGPoint(x: 100, y: 590); e.pointerAt = { at }
                    let left = e.eyesToPointer(); at = CGPoint(x: 1200, y: 600); let right = e.eyesToPointer()
                    at = CGPoint(x: 580, y: 100); let up = e.eyesToPointer(); at = CGPoint(x: 590, y: 600); let close = e.eyesToPointer()
                    at = CGPoint(x: 100, y: 590); _ = e.filmShapes(for: .idle, at: Date())
                    let asked = sent.contains { ($0["type"] as? String) == "film" && ($0["scene"] as? String) == "idle" && ($0["given"] as? [String: Any])?["gaze"] as? String == "left" && ($0["given"] as? [String: Any])?["eyes"] == nil }
                    UserDefaults.standard.set(false, forKey: "eyesFollow"); let off = e.eyesToPointer(); UserDefaults.standard.removeObject(forKey: "eyesFollow")
                    check("eyes: in idle they look towards the pointer (an idle film with those eyes); close by, or off in Settings, they don't",
                          left == "left" && right == "right" && up == "up" && close == nil && asked && off == nil)
                }
                do {    // scenes taken out in Settings: not played, not told; a mood or a scene the app shows by name stays
                    giveTestPastimes()
                    let urgentListed = CharacterPack.listedCharacters()
                    var withUrgent = urgentListed; if let i = withUrgent.firstIndex(where: { $0["id"] as? String == "octopus" }), var said = withUrgent[i]["said"] as? [[String: Any]] { said.append(["name": "urgent", "about": "waves", "when": "", "seconds": 3]); withUrgent[i]["said"] = said }
                    CharacterPack.setScripted(withUrgent)
                    let took = CharacterPack.setRemoved("kite", of: "octopus", true), refusedMood = CharacterPack.setRemoved("idle", of: "octopus", true), refusedUsed = CharacterPack.setRemoved("urgent", of: "octopus", true)
                    let m = Model(); m.testSend = { _ in }
                    let gone = CharacterPack.chosen.pastime("kite") == nil && !m.playable.contains { $0.name == "kite" } && CharacterPack.chosen.listed["kite"] != nil
                        && CharacterPack.chosen.said["idle"] != nil && CharacterPack.chosen.said["urgent"] != nil && CharacterPack.chosen.pastime("coffee") != nil
                    let saved = (try? String(contentsOf: CharacterPack.removedFile, encoding: .utf8))?.contains("kite") == true
                    CharacterPack.setRemoved("kite", of: "octopus", false)
                    let back = CharacterPack.chosen.pastime("kite") != nil && m.playable.contains { $0.name == "kite" }
                    // Taken out while it plays it: it stops, a look's plan drops it, and the helper is told.
                    var sent: [[String: Any]] = []; let p = Model(); p.testSend = { sent.append($0) }
                    p.pastime = ("kite", Date(), Date().addingTimeInterval(60)); p.drift = ["kite", "coffee"]; p.driftLasts = ["kite": 30]
                    p.setSceneRemoved("kite", true)
                    let stopped = p.pastime == nil && p.drift == ["coffee"] && p.driftLasts["kite"] == nil
                        && (sent.last { $0["type"] as? String == "character" }?["removed"] as? [String]) == ["kite"]
                    p.setSceneRemoved("kite", false)
                    check("scenes: one taken out while it plays stops, leaves the look's plan, and the helper is told which are out", stopped
                          && (sent.last { $0["type"] as? String == "character" }?["removed"] as? [String]) == [])
                    check("scenes: one taken out in Settings isn't played or told, and is kept as taken out; a mood or a scene the app shows by name can't be; put back, it plays again",
                          took && !refusedMood && !refusedUsed && gone && saved && back && CharacterPack.removed("octopus").isEmpty)
                    CharacterPack.setScripted(urgentListed)
                }
                do {    // who it is, in words: its own text beside its scripts; Settings writes the user's copy
                    let parsed = CharacterText(parsing: "---\nname: Kit {x}\nvoice: kokoro:am_puck\nodd: no\n---\n\nYou are {name}.\n")
                    check("character text: the header's known keys, plain; the rest is its text", parsed["name"] == "Kit x" && parsed["voice"] == "kokoro:am_puck" && parsed.header["odd"] == nil && parsed.text == "You are {name}."
                          && CharacterText(parsing: parsed.written) == parsed && CharacterText(parsing: "no header").text == "no header")
                    let octopus = CharacterText.original("octopus"), alpaca = CharacterText.original("alpaca")
                    check("character text: the octopus is Buddy, Жучок, with six legs; every skin is Buddy to begin with; both have looks", octopus?["name"] == "Buddy" && octopus?["nameUk"] == "Жучок" && octopus?["body"].contains("six short legs") == true
                          && alpaca?["name"] == "Buddy" && alpaca?["nameUk"] == "Жучок" && alpaca?["creature"] == "alpaca" && octopus?.text.contains("## Looks") == true && alpaca?.text.contains("## Looks") == true && CharacterPack.named("octopus")?.creature == "octopus")
                    UserDefaults.standard.set("alpaca", forKey: "character")
                    CharacterText.save("alpaca") { $0["name"] = "Clio"; $0["voice"] = "kokoro:am_puck" }
                    let who = SettingsView.WhoForm()
                    let onlyTemper = !who.text.isEmpty && who.text == alpaca?.originalTemperament &&
                        !who.text.contains("##") && !who.text.contains("{name}") && !who.edited
                    CharacterText.save("alpaca") { $0.temperament = "Curious\nand gentle." }
                    who.load()
                    let ownText = try? String(contentsOf: CharacterText.ownFile("alpaca"), encoding: .utf8)
                    check("Who it is exposes one trait and stores no shared instructions",
                          onlyTemper && who.edited && who.text == "Curious and gentle." &&
                          ownText?.contains("##") == false && CharacterText.of("alpaca")?.text == alpaca?.text)
                    CharacterText.save("alpaca") { $0.temperament = "" }
                    who.load()
                    check("personality reset keeps names and voices", !who.edited && who.text == alpaca?.originalTemperament &&
                          who.name == "Clio" && CharacterText.of("alpaca")?["voice"] == "kokoro:am_puck")
                    check("character text: Settings writes a copy; the name, he or she and the wake phrase follow", Persona.name == "Clio" && Persona.gender == "male" && Persona.spellings.contains("clio") && CharacterText.edited("alpaca") && CharacterText.original("alpaca")?["name"] == "Buddy")
                    CharacterText.save("alpaca") { $0.text = String(repeating: "x", count: 20000) }
                    check("character text: a text too long is cut", CharacterText.of("alpaca")?.text.count == CharacterText.longest && CharacterText.of("alpaca")?["name"] == "Clio")
                    CharacterText.restore("alpaca")
                    check("character text: back to the original", Persona.name == "Buddy" && !CharacterText.edited("alpaca") && Persona.gender == "female")
                    CharacterText.save("alpaca") { $0["nameUk"] = "Мурка" }
                    let ukOnly = (Persona.name, Persona.nameUk, Whisper.names)
                    CharacterText.restore("alpaca"); CharacterText.save("alpaca") { $0["name"] = "Clio" }
                    let enOnly = Persona.nameUk
                    CharacterText.save("alpaca") { $0["nameUk"] = "Кліо" }
                    let both = (Persona.name, Persona.nameUk)
                    CharacterText.restore("alpaca")
                    check("character text: a name given in one language only is its name in the other too, until given there; the transcriber is told it",
                          ukOnly.0 == "Murka" && ukOnly.1 == "Мурка" && ukOnly.2.hasPrefix("Murka, Мурка,") && enOnly == "Clio" && both == ("Clio", "Кліо")
                          && Persona.latin("Їжачок Ґудзик") == "Yizhachok Gudzyk" && Persona.name == "Buddy" && Persona.nameUk == "Жучок")
                    // Each character keeps its own name and voice: picking another and coming back brings them back.
                    let ownVoiceUk = "supertonic:" + (Speaker.supertonicVoices.last ?? "")
                    UserDefaults.standard.set("alpaca", forKey: "character"); CharacterText.save("alpaca") { $0["nameUk"] = "Лілі"; $0["voiceUk"] = ownVoiceUk }
                    let asAlpaca = (Persona.nameUk, Speaker.characterVoiceUk)
                    UserDefaults.standard.set("octopus", forKey: "character")
                    let asOctopus = (Persona.nameUk, Speaker.characterVoiceUk)
                    UserDefaults.standard.set("alpaca", forKey: "character")
                    let backToAlpaca = (Persona.nameUk, Speaker.characterVoiceUk)
                    CharacterText.restore("alpaca"); UserDefaults.standard.set("octopus", forKey: "character")
                    check("character text: each character keeps its own name and voice, and they come back with it",
                          asAlpaca == ("Лілі", ownVoiceUk) && asOctopus.0 == "Жучок" && asOctopus.1 != ownVoiceUk && backToAlpaca == asAlpaca)
                    CharacterText.save("kit") { $0["name"] = "Kit" }
                    check("character text: one the user made with no text starts from the octopus's words, without its body", CharacterText.of("kit")?.text == octopus?.text && CharacterText.of("kit")?["body"] == "" && CharacterText.of("kit")?["name"] == "Kit")
                    CharacterText.restore("kit")
                    check("voices: one the pickers don't offer is the default, and so is the default written out", Speaker.known("kokoro:am_puck", ukrainian: false) == "kokoro:am_puck" && Speaker.known("kokoro:zz_nobody", ukrainian: false) == ""
                          && Speaker.known("ghost-voice", ukrainian: false) == "" && Speaker.known(Speaker.defaultVoice, ukrainian: false) == "" && Speaker.known("holos:Speaker_1", ukrainian: true) == (Speaker.holosInstalled ? "holos:Speaker_1" : "") && Speaker.known("supertonic:F9", ukrainian: true) == ""
                          && Speaker.known("supertonic:M3", ukrainian: true) == "supertonic:M3" && Speaker.known("com.apple.voice.compact.en-GB.Daniel", ukrainian: false) == ""
                          && Speaker.voices.prefix(1).allSatisfy { Speaker.known($0.identifier, ukrainian: false) == $0.identifier })
                    // One put in the data folder: its text is in its folder, where the helper lists it.
                    let kitFolder = Setup.profile.file("characters").appendingPathComponent("kit"), kitFile = kitFolder.appending(path: "character.md"), listedBefore = CharacterPack.listedCharacters()
                    CharacterPack.setScripted(listedBefore + [["id": "kit", "own": true, "folder": kitFolder.path, "title": "Kit", "scenes": ["idle"]]])
                    try? FileManager.default.createDirectory(at: kitFolder, withIntermediateDirectories: true)
                    try? Data("---\nname: Kit\nvoice: kokoro:am_puck\n---\n\nYou are {name}.\n".utf8).write(to: kitFile)
                    UserDefaults.standard.set("kit", forKey: "character"); CharacterText.reload()
                    let ownVoice = Speaker.characterVoice, ownGender = Persona.gender
                    CharacterText.save("kit") { $0["voice"] = Speaker.written("", over: "kokoro:am_puck", ukrainian: false) }      // the default picked over a voice of its own
                    check("voices: a made character's own voice, and the default chosen over it", ownVoice == "kokoro:am_puck" && ownGender == "male" && Speaker.characterVoice == "" && Persona.gender == "female" && CharacterText.edited("kit"))
                    CharacterText.save("kit") { $0["voice"] = Speaker.written("kokoro:am_puck", over: "kokoro:am_puck", ukrainian: false) }
                    check("voices: its own voice picked again leaves no copy", !CharacterText.edited("kit") && Speaker.characterVoice == "kokoro:am_puck")
                    try? Data("---\nname: Kit\nvoice: kokoro:zz_nobody\nvoiceUk: supertonic:M3\n---\n".utf8).write(to: kitFile); CharacterText.reload()
                    CharacterText.save("kit") { $0["voice"] = Speaker.written("", over: "kokoro:zz_nobody", ukrainian: false) }
                    let ukOwn = Speaker.characterVoiceUk
                    CharacterText.save("kit") { $0["voiceUk"] = Speaker.written("", over: "supertonic:M3", ukrainian: true) }
                    check("voices: the default over an unknown voice leaves no copy; in Ukrainian, the default over its own is kept", ukOwn == "supertonic:M3" && Speaker.characterVoiceUk == "" && Speaker.characterVoice == ""
                          && ((try? String(contentsOf: CharacterText.ownFile("kit"), encoding: .utf8)) ?? "").contains("voiceUk: supertonic:F2") && !((try? String(contentsOf: CharacterText.ownFile("kit"), encoding: .utf8)) ?? "").contains("voice: kokoro"))
                    CharacterText.restore("kit"); try? FileManager.default.removeItem(at: kitFolder); CharacterPack.setScripted(listedBefore)
                    UserDefaults.standard.set("nonsense", forKey: "character")
                    check("character text: an unknown character speaks as the octopus", CharacterText.chosen.text == octopus?.text && Persona.name == "Buddy")
                    UserDefaults.standard.set("octopus", forKey: "character")
                    CharacterText.save("octopus") { $0["voice"] = "kokoro:am_puck" }
                    let kept = (try? String(contentsOf: CharacterText.ownFile("octopus"), encoding: .utf8)) ?? ""
                    check("character text: the copy keeps only what changed, so the rest still comes from its own text", kept.contains("voice: kokoro:am_puck") && !kept.contains("Who you are") && kept.contains("name: \n")
                          && CharacterText.of("octopus")?.text == octopus?.text && CharacterText.of("octopus")?["name"] == "Buddy")
                    CharacterText.save("octopus") { $0["voice"] = "" }
                    check("character text: a change undone leaves no copy", !CharacterText.edited("octopus"))
                    CharacterText.save("octopus") { $0["name"] = "Ink" }
                    check("character text: one with no text of its own takes the octopus's as the user has it", CharacterText.of("fox")?["name"] == "Ink")
                    CharacterText.restore("octopus")
                }
                do {    // a reply's expression: every eye, mouth and sign draws; reflex moods hide it
                    let words = ["wink grin", "sad frown drop", "squint o ?", "cross open !", "happy smile heart", "wide o bulb", "closed smile zzz", "up grin note", "left none spark"]
                    let faces = words.compactMap(Expression.init)
                    check("expression: up to three words for eyes, mouth and a sign; anything else is nothing", faces.count == words.count && faces[1].sign == .drop && faces[3].eyes == .cross && Expression("hello there") == nil && Expression("Happy")?.eyes == .happy
                          && Expression.shows(in: .talking) && !Expression.shows(in: .listening))
                }
                typealias A = Sound.App
                do {   // Drawn only when the picture changes: a film says when that is.
                    let still: [String: Any] = ["name": "idle", "about": "", "when": "any", "fps": 15, "seconds": 4, "loop": true, "frames": (0..<60).map { _ in [["r", 0, 0, 1, 1, "#ffffff", 1]] }]
                    let lively: [String: Any] = ["name": "petted", "about": "", "when": "any", "fps": 15, "seconds": 2, "loop": true, "frames": (0..<30).map { i in [["r", Double(i), 0, 1, 1, "#ffffff", 1]] }]
                    let quiet = Model(), clock = FrameClock(), from = Date().addingTimeInterval(100)
                    quiet.films["octopus/idle"] = Film(still); quiet.films["octopus/petted"] = Film(lively); quiet.filmFresh = ["octopus/idle", "octopus/petted"]
                    clock.look(quiet, now: from)
                    for i in 1...120 { clock.look(quiet, now: from.addingTimeInterval(Double(i) * 0.025)) }       // three idle seconds of the key clock
                    let idleFrames = clock.frames
                    quiet.petted(now: from.addingTimeInterval(3.01))
                    let noticed = clock.look(quiet, now: from.addingTimeInterval(3.025))
                    for i in 1...40 { clock.look(quiet, now: from.addingTimeInterval(3.025 + Double(i) * 0.025)) }  // one second of being stroked
                    check("a picture that stays is drawn a few times in three seconds; a change of mood is drawn at once and then as its film changes", idleFrames <= 4 && noticed && clock.mood == .petted && (10...30).contains(clock.frames - idleFrames - 1))
                }
                do {   // Eyes follow in idle and in a calm scene that says so (sitting), never in a busy one or another mood.
                    let calm: [String: Any] = ["name": "sitting", "about": "", "when": "any", "fps": 15, "seconds": 4, "loop": true, "looksAround": true, "frames": (0..<60).map { _ in [["r", 0, 0, 1, 1, "#ffffff", 1]] }]
                    var busy = calm; busy["name"] = "juggling"; busy["looksAround"] = false
                    let f = Model(); f.films["octopus/sitting"] = Film(calm); f.films["octopus/juggling gaze=left"] = Film(busy)
                    let parts = [f.eyesFree(.idle, scene: "idle"), f.eyesFree(.pastime, scene: "idle"), f.eyesFree(.pastime, scene: "sitting"), !f.eyesFree(.pastime, scene: "juggling"), !f.eyesFree(.thinking, scene: "thinking"), !f.eyesFree(.pastime, scene: "kite")]
                    check("eyes: free in idle, also chosen as a pastime, and in a calm scene (sitting); not while juggling, thinking or in a scene it hasn't got \(parts)", !parts.contains(false))
                }
                do {   // A still idle picture: the pointer moving to another side is drawn at once, not when the film next changes.
                    let still: [String: Any] = ["name": "idle", "about": "", "when": "any", "fps": 15, "seconds": 4, "loop": true, "frames": (0..<60).map { _ in [["r", 0, 0, 1, 1, "#ffffff", 1]] }]
                    let watcher = Model(), clock = FrameClock(), from = Date().addingTimeInterval(100)
                    watcher.films["octopus/idle"] = Film(still); watcher.filmFresh = ["octopus/idle"]; watcher.testSend = { _ in }
                    watcher.creatureFrame = { CGRect(x: 500, y: 500, width: 160, height: 180) }
                    var at = CGPoint(x: 100, y: 590); watcher.pointerAt = { at }
                    clock.look(watcher, now: from); _ = clock.look(watcher, now: from.addingTimeInterval(0.025))
                    let before = clock.frames
                    at = CGPoint(x: 1200, y: 600); clock.look(watcher, now: from.addingTimeInterval(0.05))
                    check("eyes: the pointer moving to the other side is drawn on the next tick, even while the idle picture stays", clock.frames == before + 1)
                }
                do {   // The facts in its status are facts only.
                    var sent: [[String: Any]] = []
                    let v = Model(); v.testSend = { sent.append($0) }; v.online = true
                    let t = Date(timeIntervalSinceReferenceDate: 800_000_000)
                    v.recentRequests = (0..<3).map { ("what time is it", t.addingTimeInterval(Double($0) * 30)) }
                    check("facts: the same request again is told as a fact, with no feeling attached", v.recentFacts(now: t.addingTimeInterval(100))["repeated"] == "the same request, 3rd time in 2 min")
                    let now = t.addingTimeInterval(100)
                    v.countdowns = [Countdown(name: "secret", ends: now.addingTimeInterval(280), seconds: 300),
                                    Countdown(name: "ended", ends: now, seconds: 600)]
                    let active = v.status(now: now)["timers"]
                    v.requestPrivate = true
                    let coarse = v.status(now: now)["timers"]
                    v.requestPrivate = false
                    v.countdowns = []
                    check("repeat status: anonymous duration and remaining time, expired excluded and private requests coarse",
                          active == "1 running, timer 300s set 280s left" && coarse == "2 running, the next in 5 min"
                          && v.status(now: now)["timers"] == "none running")
                    v.recentRequests = [("hi", t)]
                    check("facts: one request is not a repeat", v.recentFacts(now: t.addingTimeInterval(30))["repeated"] == nil)
                    v.recentRequests = []; sent = []
                    let userStatus = { (sent.last { $0["type"] as? String == "user" }?["status"] as? [String: String]) ?? [:] }
                    v.input = "what's new"; v.submit(); let first = userStatus(); v.receive(["type": "done", "ok": true, "turn": v.turn])
                    v.input = "what's new"; v.submit(); let second = userStatus(); v.receive(["type": "done", "ok": true, "turn": v.turn])
                    check("rhythm: each request goes with its pace, counting itself; the same one again is told",
                          first["requests"]?.hasPrefix("1 in the last 10 min with this one, no usual range yet") == true && first["this request"] == nil && first["this hour"] != nil
                          && second["requests"]?.hasPrefix("2 in the last 10 min") == true && second["this request"]?.contains("after the one before") == true
                          && second["repeated"]?.hasPrefix("the same request, 2nd time") == true && v.rhythm.burstsSeen == 2)
                    v.online = false; v.engine = "cloud"; v.input = "later"; v.submit()
                    let whileHeld = v.rhythm.burstsSeen; v.online = true; v.sendHeld(now: Date()); v.receive(["type": "done", "ok": true, "turn": v.turn])
                    check("rhythm: a request held for the connection is counted once, when it goes", whileHeld == 2 && v.rhythm.burstsSeen == 3 && v.recentRequests.count == 3)
                    v.input = "and now"; v.submit(); v.online = false; v.fail("fetch failed")
                    let dropped = v.heldRequest?.counted == true; v.online = true; v.sendHeld(now: Date())
                    let again = userStatus(); v.receive(["type": "done", "ok": true, "turn": v.turn])
                    check("rhythm: one that went out, lost the connection and was sent again is still one request", dropped && v.rhythm.burstsSeen == 4 && again["repeated"] == nil)
                    v.attachments = ["/nowhere/a.txt"]; v.deliverRequest("summarise this", canHold: false); v.receive(["type": "done", "ok": true, "turn": v.turn])
                    v.attachments = ["/nowhere/b.txt"]; v.deliverRequest("summarise this", canHold: false); let otherFile = userStatus(); v.receive(["type": "done", "ok": true, "turn": v.turn])
                    check("rhythm: the same action on another file is not a repeat", otherFile["repeated"] == nil && v.rhythm.burstsSeen == 6)
                    v.heldRequest = nil; v.attachments = ["/nowhere/c.txt"]; v.input = "what is in it"; v.submit(); v.online = false; v.fail("fetch failed"); v.online = true
                    check("a request with a file that lost the connection is not held (sent again, it would go without the file)", v.heldRequest == nil)
                    v.busy = false; v.input = "is it raining"; v.submit(); v.online = false; v.fail("fetch failed"); v.online = true; v.sendHeld(now: Date()); v.online = false; v.fail("fetch failed"); v.online = true
                    check("a held request sent again that loses the connection once more is held again", v.heldRequest?.text == "is it raining")
                    v.heldRequest = nil; v.receive(["type": "done", "ok": true, "turn": v.turn])
                }
                do {   // The user's rhythm: counts with a prior of ten, a half-life of about three weeks, no range before 30.
                    let t = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: Date(timeIntervalSinceReferenceDate: 800_000_000))!
                    let fresh = Rhythm(), none = fresh.facts(now: t, quiet: (22, 7))
                    check("rhythm: with the prior alone it has no usual range, and says so as a number",
                          none["requests"] == "0 in the last 10 min with this one, no usual range yet, 0 recent seen" && none["this request"] == nil && fresh.usualBurst == nil
                          && Rhythm.usual(Array(repeating: 0, count: 8), Rhythm.burstPrior) == (0, 3) && none["this hour"]?.hasPrefix("10 to 11, you made requests in it on about 50 percent of days, 0 days seen") == true)
                    var r = Rhythm()
                    for i in 0...200 { r.request(at: t.addingTimeInterval(Double(i) * 60)) }
                    let told = r.facts(now: t.addingTimeInterval(200 * 60 + 30), quiet: (22, 7))
                    check("rhythm: 200 gaps of a minute make that the usual gap, told beside the numbers now",
                          Rhythm.usual(r.gap, Rhythm.gapPrior) == (2, 2) && r.usualGap == "49 s to 2 min" && told["this request"] == "60 s after the one before, usual gap 49 s to 2 min"
                          && told["requests"] == "10 in the last 10 min with this one, usual for you 9 to 12")
                    var faded = r; faded.request(at: Calendar.current.date(byAdding: .day, value: 120, to: t)!)
                    check("rhythm: what was seen long ago fades, \"enough\" with it", faded.usualBurst == nil && faded.usualGap == nil && faded.daysSeen == 1
                          && abs(faded.burstWeight - (r.burstWeight * pow(0.97, 120) + 1)) < 1e-6)
                    // A month of one pace, then a month of another: the new one is followed.
                    var shift = Rhythm(), before: [Double] = []
                    for day in 0..<60 {
                        let start = Calendar.current.date(byAdding: .day, value: day, to: t)!, gap = day < 30 ? 60.0 : 1200
                        for i in 0..<10 { shift.request(at: start.addingTimeInterval(Double(i) * gap)) }
                        if day == 29 { before = shift.gap }
                    }
                    let minute = Rhythm.gapBin(60), twenty = Rhythm.gapBin(1200)
                    check("rhythm: a change of pace is followed within 30 days, the old one weighing less", before.max() == before[minute] && before[twenty] == 0 && shift.gap.max() == shift.gap[twenty] && shift.gap[twenty] > 2 * shift.gap[minute]
                          && shift.daysSeen == 59 && shift.hours[10] > shift.hours[3])
                    var around = Rhythm()
                    for day in 0..<3 { for _ in 0..<4 { around.happened("stroked", at: Calendar.current.date(byAdding: .day, value: day, to: t)!) } }
                    check("rhythm: how often a thing around it comes, a day over the days before, and today so far",
                          around.often(["stroked", "shook"]) == "stroked about 4.0 a day, 4 today so far; shook about 0.0 a day, 0 today so far (over the 2 days before)"
                          && Rhythm().often(["stroked"]) == "stroked 0 today so far (no day before today seen)")
                    var r2 = Rhythm(); r2.request(at: t); r2.request(at: t.addingTimeInterval(60))
                    for i in 0..<40 { r2.request(at: t.addingTimeInterval(120 + Double(i) * 60)) }
                    check("rhythm: Settings in Ukrainian throughout", r2.summary(uk: true).contains("запитів за 10 хв; проміжки") && r2.summary(uk: true).range(of: "[a-z]", options: .regularExpression) == nil)
                    let saved = FileManager.default.temporaryDirectory.appending(path: "rhythm-\(UUID().uuidString).json")
                    let m = Model(); m.rhythm = r; m.rhythmFile = saved; m.rhythmChanged()
                    let again = Model(); again.rhythmFile = saved
                    let json = (try? JSONSerialization.jsonObject(with: Data(contentsOf: saved))) as? [String: Any] ?? [:]
                    let noText = json.values.allSatisfy { !($0 is String) && !(($0 as? [Any])?.contains { $0 is String } ?? false) }
                    var odd = r; odd.burst = [1]; Store.save(odd, to: saved); let third = Model(); third.rhythmFile = saved
                    var kept = r; kept.recent = []
                    check("rhythm: kept in its file, only numbers (the last ten minutes stay in memory); a file of another shape is not used", again.rhythm == kept && !json.isEmpty && noText && third.rhythm == Rhythm())
                    try? FileManager.default.removeItem(at: saved)
                }
                do {   // A card left waiting with no look to be had (offline): one reminder when the user is back, then settled the safe way.
                    var sent: [[String: Any]] = []
                    let w = Model(); w.testSend = { sent.append($0) }; w.online = false
                    var present = false; w.userPresent = { present }
                    var alerts: [String] = []; w.onAlert = { alerts.append($0) }
                    let t = Date(timeIntervalSinceReferenceDate: 900_000_000)
                    w.busy = true; w.receive(["type": "permission", "id": 5, "tool": "Bash", "detail": "ls", "sessionRule": ""]); w.busy = false
                    alerts = []
                    w.notify(now: t); w.notify(now: t.addingTimeInterval(600))
                    check("away, it doesn't remind", alerts.isEmpty && w.approvals.count == 1)
                    present = true; w.notify(now: t.addingTimeInterval(601))
                    check("back at the Mac, it reminds once", alerts.count == 1)
                    w.notify(now: t.addingTimeInterval(650))
                    check("and only once", alerts.count == 1 && w.approvals.count == 1)
                    w.notify(now: t.addingTimeInterval(601 + Notices.settleAfter + 1))
                    check("still no answer: the action is cancelled", w.approvals.isEmpty && sent.contains { $0["type"] as? String == "permission" && $0["allow"] as? Bool == false })
                }
                do {   // A finished Claude Code session's card goes by itself after 15 seconds; a waiting one stays.
                    let c = Model(); c.testSend = { _ in }
                    let t = Date(timeIntervalSinceReferenceDate: 910_000_000)
                    c.notices = [Notice(id: "companion|done|s1", heading: "Claude Code", title: "claude-assistant: finished", detail: ""),
                                 Notice(id: "companion|waiting|s2", heading: "Claude Code", title: "other: waits for you", detail: "")]
                    c.noticeShownAt = ["companion|done|s1": t, "companion|waiting|s2": t]
                    c.notify(now: t.addingTimeInterval(10)); let early = c.notices.count
                    c.notify(now: t.addingTimeInterval(16))
                    check("a finished session's card goes after 15 seconds; one waiting for you stays", early == 2 && c.notices.map(\.id) == ["companion|waiting|s2"])
                }
                check("the real list of sounding apps can be read", Sound.apps().allSatisfy { !$0.bundle.isEmpty })

                func moves(_ xs: [Double], every: Double, _ w: inout Wiggle) -> Bool { var hit = false; for (i, x) in xs.enumerated() { if w.feed(x: x, time: Double(i) * every) { hit = true } }; return hit }
                let toAndFro = (0..<40).map { i -> Double in let k = i % 8; return Double(k < 4 ? k : 8 - k) * 10 }
                var stroke = Wiggle(travel: 14, turns: 4); check("to and fro over it is stroking", moves(toAndFro, every: 0.05, &stroke))
                stroke = Wiggle(travel: 14, turns: 4); check("passing over, or trembling, is not", !moves((0..<40).map { Double($0) * 6 }, every: 0.05, &stroke) && !moves((0..<40).map { Double($0 % 2) * 3 }, every: 0.05, &stroke))
                stroke = Wiggle(travel: 14, turns: 4); check("nor slow wandering back and forth", !moves(toAndFro, every: 0.3, &stroke))

                // The state as numbers: readings, never conclusions; which app and the Mac's state go only to the deciders.
                do {
                    let mac = MacState(thermal: 0, lowPowerMode: false, memoryUsed: 31.3, memoryTotal: 64, pressure: 1, swap: 0.5, load: 2.13, cores: 18, busy: 12, diskFree: 1425.2, diskTotal: 1858, battery: 80, onBattery: false, charging: false)
                    check("Mac state: one line of numbers", mac.line == "memory 31.3 of 64.0 GB used, pressure normal, swap 0.5 GB; processor 12 percent busy, load 2.1 on 18 cores; disk 1425 of 1858 GB free; heat nominal; low power mode off")
                    let unread = MacState(thermal: 2, lowPowerMode: true, memoryTotal: 16, load: 0.5, cores: 8)
                    check("Mac state: a reading that failed is left out, not shown as 0", unread.line == "processor load 0.5 on 8 cores; heat serious; low power mode on" && unread.batteryText == "no battery")
                    check("Mac state: the battery in words, without a percent sign; macOS's own warning apart", mac.batteryText == "80 percent, on the charger" && mac.warningText == ""
                          && MacState(battery: 7, onBattery: true, warning: 2).batteryText == "7 percent, on battery" && MacState(battery: 7, onBattery: true, warning: 2).warningText == ", macOS warns the battery is about to run out" && MacState(battery: 60, charging: true).batteryText == "60 percent, on the charger, charging")
                    check("weather: the sky in a word from the code", Weather.from(code: 63, temperature: 8, daytime: true).sky == "rain" && Weather.sky(0) == "clear" && Weather.sky(75) == "snow" && Weather.sky(96) == "thunderstorm" && Weather.sky(4) == ""
                          && Weather.from(code: 0, temperature: 28.6, daytime: false).words == "outside 29 °C, clear, dark")
                    let reader = MacReader(), first = reader.read()
                    var latest = reader.read()
                    for _ in 0..<20 where latest.busy == nil || latest.diskTotal == nil {
                        try? await Task.sleep(for: .milliseconds(100))
                        latest = reader.read()
                    }
                    check("Mac state: core count and installed memory are available", first.memoryTotal > 1 && first.cores > 0)
                    check("Mac state: used memory is available", latest.memoryUsed != nil)
                    check("Mac state: CPU load needs two samples", first.busy == nil && latest.busy != nil)
                    check("Mac state: disk capacity is available", (latest.diskTotal ?? 0) > 1)
                    check("app names: Music resolves in Launch Services", Sound.name(of: "com.apple.Music") == "Music")
                    check("app names: a Music helper resolves to its app", Sound.name(of: "com.apple.Music.helper.Renderer") == "Music")
                    check("app names: WebKit is a web page", Sound.name(of: "com.apple.WebKit.GPU") == "a web page")
                    check("app names: missing apps fall back to a bundle component", Sound.name(of: "org.example.nothing-here") == "nothing-here")

                    let w = Model(); w.testDeliver = { _ in }
                    var state = mac, sounding: [Sound.App] = []
                    w.sense = { sounding }; w.readMac = { state }
                    var at = date(6, 23, 30)
                    @MainActor func feel(_ seconds: Double = 3) { at = at.addingTimeInterval(seconds); w.notice(now: at) }
                    feel()
                    check("status: the battery as a number, no hour and no music; nothing about sound while none plays", w.status(now: at)["battery"] == "80 percent, on the charger" && w.status(now: at)["hour"] == nil && w.status(now: at)["sound"] == nil && w.status(now: at)["music"] == nil)
                    state = MacState(thermal: 0, lowPowerMode: false, memoryUsed: 31.3, memoryTotal: 64, pressure: 1, swap: 0.5, load: 2.13, cores: 18, busy: 12, diskFree: 1425.2, diskTotal: 1858, battery: 15, onBattery: true, warning: 1); feel()
                    check("status: a low battery is its number, not \"low\", and macOS's warning stays out", w.status(now: at)["battery"] == "15 percent, on battery")
                    sounding = [A(bundle: "com.apple.Music", playing: true, recording: false), A(bundle: Bundle.main.bundleIdentifier ?? "", playing: true, recording: false), A(bundle: "", playing: true, recording: false)]; feel()
                    check("sound: one reading is not yet sound (a chime)", w.soundSince == nil && w.status(now: at)["sound"] == nil)
                    let began = at; feel()
                    check("sound: repeated callbacks before ten seconds stay out of status", w.soundSince == nil && w.status(now: at)["sound"] == nil)
                    feel(7)
                    check("sound: at ten seconds it counts from the first reading", w.soundSince == began)
                    feel(12 * 60)
                    check("status: sound as minutes of output, without the app", w.status(now: at)["sound"] == "output running for 12 min")
                    let around = w.aroundText(now: at)
                    check("around: the whole state, with the app's name, the Mac's line and the body; its own voice is no sound", around.hasPrefix("time: Thursday 10 June 2027 23:12; battery: 15 percent, on battery, macOS warns the battery is low; sound: output from Music running for 12 min, content unknown (output alone does not establish music);")
                          && around.contains("Mac: memory 31.3 of 64.0 GB used, pressure normal, swap 0.5 GB; processor 12 percent busy") && around.contains("last request: none since the app started") && around.contains("your body: "))
                    check("status: never the Mac's line, the app's name or macOS's warning", !w.status(now: at).values.contains { $0.contains("Music") || $0.contains("memory") || $0.contains("processor") || $0.contains("warns") })
                    sounding = []; feel(10); sounding = [A(bundle: "com.apple.Music", playing: true, recording: false)]; feel()
                    check("sound: a pause between two songs is not a stop", w.soundSince == began)
                    sounding = []; feel(); feel(25)
                    check("sound: 20 seconds of quiet is a stop, and the state says how long it ran", w.soundSince == nil && w.aroundText(now: at.addingTimeInterval(120)).contains("sound: none; it stopped 2 min ago after running for 12 min"))
                    w.inCallNow = false; sounding = [A(bundle: "us.zoom.xos", playing: true, recording: true)]; feel(); feel(); feel()
                    check("sound: a call is not sound playing, in the status or the state", w.inCallNow && w.soundSince == nil && w.status(now: at)["sound"] == nil && w.aroundText(now: at).contains("sound: the user is in a call"))
                    sounding = []; feel()
                }

                // What the sound is like: Apple's classifier's labels go with the sound's
                // start and in the state; a new strongest label that holds is a change of its own.
                do {
                    UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "weatherLooks": false, "quietFrom": 16, "quietTo": 7], forName: UserDefaults.argumentDomain)
                    let k = Model(); k.testDeliver = { _ in }
                    var told: [[String: Any]] = [], heard: [SoundKind.Label] = [.init(name: "music", confidence: 0.93), .init(name: "singing", confidence: 0.71), .init(name: "acoustic_guitar", confidence: 0.4), .init(name: "speech", confidence: 0.1)]
                    var asked: [Bool] = []
                    k.testSend = { if $0["type"] as? String == "around" { told.append($0) } }
                    let music = A(bundle: "com.apple.Music", playing: true, recording: false), zoom = A(bundle: "us.zoom.xos", playing: true, recording: true)
                    var sounding: [Sound.App] = []
                    k.sense = { sounding }; k.readMac = { MacState(memoryTotal: 16, pressure: 1, cores: 8, battery: 70, onBattery: false) }; k.sinceInput = { 125 }
                    k.soundKinds = { playing in asked.append(playing); return playing ? heard : [] }
                    var at = date(3, 15)
                    @MainActor func tick(_ seconds: Double = 3) { at = at.addingTimeInterval(seconds); k.notice(now: at) }
                    tick(); sounding = [music]; for _ in 0..<5 { tick() }
                    let started = told.last?["change"] as? String ?? "", state = told.last?["state"] as? String ?? ""
                    check("sound kind: its start is told with what it sounds like, the strongest three with their confidence",
                          started.hasSuffix("sound output started, from Music; it sounds like music 0.93, singing 0.71, acoustic guitar 0.40") && state.contains("sounds like music 0.93"))
                    let before = told.count
                    heard = [.init(name: "music", confidence: 0.6), .init(name: "acoustic_guitar", confidence: 0.5)]; for _ in 0..<5 { tick() }
                    check("sound kind: the same strongest sound, a little different, is no change", told.count == before)
                    heard = [.init(name: "singing", confidence: 0.88), .init(name: "music", confidence: 0.3)]; tick(); tick()
                    let early = told.count
                    for _ in 0..<4 { tick() }
                    check("sound kind: another strongest sound (one of the three told too) that holds 10 seconds is a change of its own, and not before",
                          early == before && told.count == before + 1 && (told.last?["change"] as? String ?? "").hasSuffix("the sound from Music now sounds like singing 0.88, music 0.30"))
                    // A look made while it plays, skipping sound (it took it for singing): music taking over still wakes it.
                    k.applyLook(["type": "looked", "id": k.aroundId, "then": ["knitting"], "skip": ["sound"], "look": 60], now: at)
                    let skipped = told.count
                    heard = [.init(name: "speech", confidence: 0.9), .init(name: "music", confidence: 0.2)]; for _ in 0..<6 { tick() }
                    check("sound kind: what the sound its look was made in is like changing wakes it, whatever it skipped",
                          told.count == skipped + 1 && (told.last?["change"] as? String ?? "").hasSuffix("the sound from Music now sounds like speech 0.90, music 0.20"))
                    k.applyLook(["type": "looked", "id": k.aroundId, "skip": ["sound"], "look": 60], now: at)
                    let beforeRepeat = told.count
                    heard = [.init(name: "music", confidence: 0.94)]; for _ in 0..<6 { tick() }
                    check("a skipped repeat on the same source stays local", told.count == beforeRepeat && k.aroundPending.contains { $0.kind == "sound" })
                    k.lookSkips = []; tick()
                    check("a deferred change goes to the next look", told.count == beforeRepeat + 1)
                    heard = [.init(name: "speech", confidence: 0.8)]; for _ in 0..<6 { tick() }
                    check("the model can still ask for each switch", told.count == beforeRepeat + 2)
                    asked = []; sounding = [music, zoom]; tick()
                    check("sound kind: not listened to in a call", asked.allSatisfy { !$0 } && !(told.last?["state"] as? String ?? "").contains("sounds like"))
                    // Apple's own classifier, on a made-up melody of plucked notes over a beat, and on silence.
                    let rate = Double(SoundRing.rate), notes = [261.6, 329.6, 392.0, 523.3, 392.0, 329.6, 293.7, 349.2]
                    let melody: [Int16] = (0..<Int(rate * 5)).map { i in
                        let t = Double(i) / rate, n = notes[Int(t / 0.3) % notes.count], local = t.truncatingRemainder(dividingBy: 0.3), beat = t.truncatingRemainder(dividingBy: 0.6)
                        let v = 0.3 * exp(-local * 6) * (sin(2 * .pi * n * t) + 0.5 * sin(4 * .pi * n * t)) + (beat < 0.05 ? 0.4 * exp(-beat * 80) * sin(2 * .pi * 60 * t) : 0)
                        return Int16(max(-1, min(1, v)) * 32767)
                    }
                    let labels = SoundKind.classify(melody, rate: rate)
                    let ring = SoundRing(); ring.add([Int16](repeating: 0, count: Int(rate * 5)))
                    check("sound kind: Apple's classifier, on this Mac, hears a melody as music; silence is not listened to",
                          labels.first?.name == "music" && (labels.first?.confidence ?? 0) > 0.5 && ring.latest(SoundKind.listens) == nil)
                    // The listener: in the background, one at a time; forgets on a stop; drops a listen under way; hears
                    // nothing that played before listening began.
                    let song = SoundRing(), past = Date().addingTimeInterval(-10); song.add(melody)
                    let listener = SoundListener()
                    let first = listener.listen(song, playing: true, now: past); let one = listener.pending
                    let twice = listener.listen(song, playing: true) == [] && listener.pending == one
                    await one?.value
                    let got = listener.listen(song, playing: true); await listener.pending?.value
                    let twiceHeard = listener.listen(song, playing: true); await listener.pending?.value
                    let fresh = SoundListener(); _ = fresh.listen(song, playing: true, now: past); let going = fresh.pending
                    let stopped = fresh.listen(song, playing: false); await going?.value
                    let afterStop = fresh.listen(song, playing: true); await fresh.pending?.value
                    let late = fresh.listen(song, playing: true)
                    check("sound kind: the listener hears in the background, one listen at a time, and gives what it heard, again and again",
                          first.isEmpty && one != nil && twice && got.first?.name == "music" && twiceHeard.first?.name == "music")
                    check("sound kind: a stop forgets what it heard and drops a listen under way; after it, sound from before is not heard",
                          stopped.isEmpty && afterStop.isEmpty && late.isEmpty)
                }

                // A focus timer and a finished Claude Code session are changes for its looks, which choose what the body does
                // and whether to tell; with no look chosen yet it works beside the user as before.
                do {
                    UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "weatherLooks": false], forName: UserDefaults.argumentDomain)
                    let r = Model(); r.testDeliver = { _ in }
                    var told: [[String: Any]] = [], films = 0
                    r.testSend = { if $0["type"] as? String == "around" { told.append($0) }; if $0["type"] as? String == "scene_film" { films += 1 } }
                    r.sense = { [] }; r.readMac = { MacState(memoryTotal: 16, pressure: 1, cores: 8, battery: 70, onBattery: false) }; r.sinceInput = { 5 }
                    var at = date(3, 10)
                    @MainActor func tick(_ seconds: Double = 3) { at = at.addingTimeInterval(seconds); r.notice(now: at) }
                    tick(); let first = told.count
                    _ = r.startFocus(minutes: 25, now: at); tick()
                    let focusLook = told.last.map { ($0["kinds"] as? [String] ?? [], $0["change"] as? String ?? "", $0["state"] as? String ?? "") }
                    check("focus: its start is a look, told until when, and each look's state says so",
                          told.count == first + 1 && focusLook?.0 == ["focus"] && focusLook?.1.contains("the user began a focus timer until") == true && focusLook?.2.contains("focus: the user's focus timer until") == true)
                    r.drift = nil; let fallback = r.mood(at: at)
                    r.drift = []; let chosen = r.mood(at: at)
                    r.drift = ["idle"]; r.driftRest = 0; r.nextPastime = at; r.lastPastime = nil; r.passTime(now: at); let plays = r.lastPastime      // not held: its look's scene is picked
                    r.driftWhile = ["idle": "sound"]; r.passTime(now: at)
                    check("sound: silence ends a tied idle scene and prevents its replay", r.pastime == nil && plays == "idle")
                    r.driftWhile = [:]
                    r.endPastime(); r.book.add(name: "ski run", about: "skis downhill", when: ["any"], script: "scene = { 3 }")
                    r.drift = ["ski run"]; r.nextPastime = at; r.passTime(now: at)
                    check("focus: a scene it drew itself waits until the focus ends, and its film is not asked for", films == 0 && r.performance == nil)
                    r.drift = []
                    check("focus: with no look's choice it works beside the user; once a look chose for its body (here: rest), that is what it does",
                          [.writing, .reading].contains(fallback) && chosen == .idle && plays == "idle")
                    r.companionFacts = ["one of the user's Claude Code sessions finished its work after 4 min"]; tick()
                    check("a finished Claude Code session is a look's change, for it to tell or not", told.last?["kinds"] as? [String] == ["claude code"]
                          && (told.last?["change"] as? String ?? "").hasSuffix("finished its work after 4 min") && r.companionFacts.isEmpty)
                    r.applyLook(["id": r.aroundId, "kinds": ["focus"], "skip": ["focus", "claude code", "made up"]], now: at)
                    check("focus and a finished session are kinds a look may choose to skip", r.lookSkips == ["focus", "claude code"])
                    r.lookSkips = []
                    r.countdowns.removeAll { $0.kind == "focus" }; r.countdowns.append(Countdown(name: "break", ends: at.addingTimeInterval(300), seconds: 300, kind: "break")); tick()
                    check("focus: its end and the break are a look, told until when", told.last?["kinds"] as? [String] == ["focus"] && (told.last?["change"] as? String ?? "").contains("the focus timer ended; a break began until"))
                    r.wishNew = "remind me less"; tick()
                    check("a wish of the user's about how often it speaks up is a look's change", told.last?["kinds"] as? [String] == ["wish"]
                          && (told.last?["change"] as? String ?? "").hasSuffix("a wish about how often you speak up: remind me less") && r.wishNew == nil)
                    _ = r.endFocus(); tick()
                    check("focus: its stop is a look too", told.last?["kinds"] as? [String] == ["focus"] && (told.last?["change"] as? String ?? "").hasSuffix("the break ended or was stopped"))
                }

                // Every change brings a look at once: one `around` message, with the
                // whole state. No gaps and no waits but the sound sense's few seconds; a look held only while the user is busy.
                do {
                    UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "weatherLooks": false, "quietFrom": 16, "quietTo": 7], forName: UserDefaults.argumentDomain)
                    let r = Model(); r.testDeliver = { _ in }
                    var told: [[String: Any]] = []
                    r.testSend = { if $0["type"] as? String == "around" { told.append($0) } }
                    var state = MacState(memoryTotal: 16, pressure: 1, cores: 8, battery: 70, onBattery: false), sounding: [Sound.App] = []
                    r.sense = { sounding }; r.readMac = { state }; r.sinceInput = { 125 }
                    var at = date(3, 15)
                    @MainActor func tick(_ seconds: Double = 3) { at = at.addingTimeInterval(seconds); r.notice(now: at) }
                    @MainActor func pass(_ seconds: Double) { var left = seconds; while left > 0 { let step = min(30, left); tick(step); left -= step } }      // time going by with the app awake
                    func kinds(_ i: Int) -> [String] { told.indices.contains(i) ? told[i]["kinds"] as? [String] ?? [] : [] }
                    func change(_ i: Int) -> String { told.indices.contains(i) ? told[i]["change"] as? String ?? "" : "" }
                    r.releaseContext = "Buddy updated from 1.0 to 1.1."
                    tick()
                    let widths = told.first?["stateWidths"] as? [Int] ?? []
                    check("each complete look field has a UTF-16 length", widths.count > 1 &&
                          widths.reduce(0, +) + 2 * (widths.count - 1) == (told.first?["state"] as? String)?.utf16.count)
                    check("around: the first sense is a look of its own start, with the whole state", told.count == 1 && kinds(0) == ["start"] && told[0]["id"] as? Int == 1
                          && change(0) == "15:00 your first look since the app started" && (told[0]["state"] as? String ?? "").hasPrefix("time: ") && (told[0]["state"] as? String ?? "").contains("keyboard and mouse: last used 2 min ago"))
                    let music = A(bundle: "com.apple.Music", playing: true, recording: false), safari = A(bundle: "com.apple.Safari", playing: true, recording: false)
                    sounding = [music]; tick(); tick(); tick(); sounding = []; for _ in 0..<10 { tick() }
                    check("around: a sound of a few seconds is no change", told.count == 1 && r.soundSince == nil)
                    sounding = [music]; tick(); tick(); tick(); tick(); tick()
                    check("only the first ordinary look carries the upgrade facts",
                          told.count == 2 && (told[0]["state"] as? String)?.contains("buddy update: Buddy updated") == true &&
                          (told[1]["state"] as? String)?.contains("buddy update:") == false)
                    check("around: sound output that has run 10 seconds is a look at once", told.count == 2 && kinds(1) == ["sound"] && change(1).hasSuffix("sound output started, from Music"))
                    for _ in 0..<5 { tick() }; sounding = []; tick(10); sounding = [music]; tick()
                    check("around: a pause between songs is nothing", told.count == 2)
                    sounding = [music, safari]; tick(); sounding = [music]; tick(); tick()
                    check("around: another app's sound for a moment is nothing", told.count == 2)
                    sounding = [music, safari]; for _ in 0..<5 { tick() }
                    check("around: another app playing beside it for 10 seconds is a change", told.count == 3 && change(2).hasSuffix("sound output now comes from Music and Safari"))
                    sounding = []; tick(); tick(25)
                    check("around: a stop is a look at once", told.count == 4 && change(3).contains("sound output stopped after running for"))
                    sounding = [music]; for _ in 0..<6 { tick() }
                    check("around: a start again right after a stop is a look too: no gap", told.count == 5 && kinds(4) == ["sound"])
                    // Chosen while the music plays, skipping sound (a dance to it): another app joining waits, its stop doesn't.
                    // On a model of its own, so the looks counted here stay as they are.
                    do {
                        let d = Model(); d.testDeliver = { _ in }; var dTold: [[String: Any]] = [], dSounding: [Sound.App] = [], dAt = at
                        d.testSend = { if $0["type"] as? String == "around" { dTold.append($0) } }
                        d.sense = { dSounding }; d.readMac = { state }; d.sinceInput = { 125 }
                        @MainActor func dTick(_ seconds: Double = 3) { dAt = dAt.addingTimeInterval(seconds); d.notice(now: dAt) }
                        dTick(); dSounding = [music]; for _ in 0..<6 { dTick() }
                        d.applyLook(["type": "looked", "id": d.aroundId, "scene": "dancing", "skip": ["sound"], "look": 60], now: dAt)
                        dSounding = [music, safari]; for _ in 0..<6 { dTick() }; let joinWaited = dTold.count == 2
                        dSounding = []; dTick(); dTick(25)
                        let last = dTold.last?["change"] as? String ?? ""
                        check("around: the stop of the sound its look was made in wakes it whatever it skipped; other sound changes wait",
                              joinWaited && dTold.count == 3 && last.contains("sound output stopped after running for") && last.contains("sound output now comes from Music and Safari"))
                        d.applyLook(["type": "looked", "id": d.aroundId, "skip": ["sound"], "look": 60, "hear": 60], now: dAt)
                        dSounding = [music]; for _ in 0..<6 { dTick() }; let startWaited = dTold.count == 3
                        dSounding = []; dTick(); dTick(25)
                        check("around: a sound that began after its look and ended before its hear= stops without waking it", startWaited && dTold.count == 3)
                        // In silence, skipping sound: a new sound that plays past hear= wakes it all the same, told what it sounds like.
                        d.applyLook(["type": "looked", "id": d.aroundId, "then": ["knitting"], "skip": ["sound"], "look": 60, "hear": 30], now: dAt)
                        dSounding = [music]; for _ in 0..<8 { dTick() }; let notYet = dTold.count == 3
                        for _ in 0..<3 { dTick() }
                        check("around: a new sound wakes it once it has played the seconds its hear= chose, whatever it skipped, and not before",
                              notYet && dTold.count == 4 && (dTold.last?["change"] as? String ?? "").hasSuffix("sound output started, from Music"))
                        check("around: its state shows the set its then= keeps", (dTold.last?["state"] as? String ?? "").contains("your then: knitting"))
                        d.applyLook(["type": "looked", "id": d.aroundId, "skip": ["sound"], "look": 60], now: dAt)
                        dSounding = []; dTick(); dTick(25); let stopped = dTold.count == 5
                        d.applyLook(["type": "looked", "id": d.aroundId, "skip": ["sound"], "look": 60], now: dAt)
                        dSounding = [music]; for _ in 0..<12 { dTick() }
                        check("around: with no hear= a skip of sound holds a new sound too", stopped && dTold.count == 5)
                        // Songs with a short gap between them: hear= counts from the music's start, over the gap.
                        dSounding = []; dTick(); dTick(25)
                        d.applyLook(["type": "looked", "id": d.aroundId, "skip": ["sound"], "look": 60, "hear": 40], now: dAt)
                        let before = dTold.count
                        dSounding = [music]; for _ in 0..<8 { dTick() }; dSounding = []; dTick(5); dSounding = [music]; for _ in 0..<3 { dTick() }
                        let early = dTold.count == before
                        for _ in 0..<2 { dTick() }
                        check("around: hear= counts from the music's start, over a short gap between songs", early && dTold.count == before + 1
                              && (dTold.last?["change"] as? String ?? "").hasSuffix("sound output started, from Music"))
                        // A failed look keeps nothing of the last one's hear=: what it chose was for that look.
                        dSounding = []; dTick(); dTick(25)
                        d.applyLook(["type": "looked", "id": d.aroundId, "skip": ["sound"], "look": 0.1, "hear": 3600], now: dAt)
                        let kept = d.lookHearAfter == 3600, sent = dTold.count
                        for _ in 0..<3 { dTick() }
                        check("around: the next look being sent forgets the last one's hear=", kept && dTold.count == sent + 1 && d.lookHearAfter == nil)
                    }
                    // A scheduled look can coincide with a notification and multiple rapid callbacks.
                    do {
                        let e = Model(); e.testDeliver = { _ in }; var eTold: [[String: Any]] = [], eSounding: [Sound.App] = [], eAt = at
                        e.testSend = { if $0["type"] as? String == "around" { eTold.append($0) } }
                        e.sense = { eSounding }; e.readMac = { state }; e.sinceInput = { 125 }
                        var classified = false
                        e.soundKinds = { if $0 { classified = true }; return [] }
                        @MainActor func eTick(_ seconds: Double = 3) { eAt = eAt.addingTimeInterval(seconds); e.notice(now: eAt) }
                        eTick(); e.applyLook(["type": "looked", "id": e.aroundId, "skip": ["sound"], "look": 0.1], now: eAt)
                        eSounding = [music]; eTick(); e.hearSound([music], now: eAt); eTick()
                        let early = eTold.count == 2 && !(eTold.last?["state"] as? String ?? "").contains("output from Music")
                        e.applyLook(["type": "looked", "id": e.aroundId, "look": 60], now: eAt)
                        eSounding = []; eTick(3); eTick(15)
                        check("sound: a notification during another look never reaches the classifier, state or stop wake", early && !classified && eTold.count == 2 && e.soundEnded == nil)
                        e.hearSound([music], now: eAt); e.hearSound([safari], now: eAt.addingTimeInterval(7))
                        e.hearSound([safari], now: eAt.addingTimeInterval(11))
                        check("sound: different apps cannot combine short bursts", e.soundSince == nil)
                    }
                    // A look sent while a sound plays that was not told yet sees it in its state: past hear=, it is not told as new.
                    do {
                        let h = Model(); h.testDeliver = { _ in }; var hTold: [[String: Any]] = [], hSounding: [Sound.App] = [], hAt = at
                        h.testSend = { if $0["type"] as? String == "around" { hTold.append($0) } }
                        h.sense = { hSounding }; h.readMac = { state }; h.sinceInput = { 125 }
                        @MainActor func hTick(_ seconds: Double = 3) { hAt = hAt.addingTimeInterval(seconds); h.notice(now: hAt) }
                        hTick(); h.applyLook(["type": "looked", "id": h.aroundId, "skip": ["sound"], "look": 0.25, "hear": 600], now: hAt)
                        hSounding = [music]; for _ in 0..<5 { hTick() }
                        let sentInSound = hTold.count == 2 && (hTold.last?["state"] as? String ?? "").contains("output from Music")
                        h.applyLook(["type": "looked", "id": h.aroundId, "skip": ["sound"], "look": 60, "hear": 20], now: hAt)
                        for _ in 0..<15 { hTick() }
                        check("around: a sound a look's state showed, past the next hear=, is not told again as started", sentInSound && hTold.count == 2)
                    }
                    // How long each scene has played today: counted while it plays, not over a sleep, new each day.
                    do {
                        let g = Model(); g.testDeliver = { _ in }; g.testSend = { _ in }
                        g.sense = { [] }; g.readMac = { state }; g.sinceInput = { 125 }
                        var gAt = at; @MainActor func gTick(_ seconds: Double) { gAt = gAt.addingTimeInterval(seconds); g.notice(now: gAt) }
                        gTick(3); g.pastime = ("knitting", gAt, gAt.addingTimeInterval(7200))
                        for _ in 0..<8 { gTick(30) }                                   // 4 min of knitting
                        g.pastime = ("stargazing", gAt, gAt.addingTimeInterval(7200)); for _ in 0..<2 { gTick(30) }; gTick(600)   // 1 min, then a sleep
                        let shown = g.aroundText(now: gAt)
                        let missed = g.aroundState(now: gAt).last
                        check("around: its state ends with the pastimes it has not played today, those played left out",
                              missed?.key == "pastimes not played lately" && missed?.value.contains("kite") == true && missed?.value.contains("knitting") == false)
                        let nextDay = gAt.addingTimeInterval(86400); g.pastime = nil; g.notice(now: nextDay)
                        check("around: its state says how long each scene has played today, most first, not counting a sleep, and starts again each day",
                              shown.contains("time in each scene today: knitting 4 min, stargazing 1 min") && !g.aroundText(now: nextDay).contains("time in each scene today"))
                    }
                    let zoom = A(bundle: "us.zoom.xos", playing: true, recording: true)
                    sounding = [zoom]; tick()
                    check("around: a call is a change of its own; its sound is not told as sound", told.count == 6 && kinds(5) == ["call"] && change(5).hasSuffix("a call began") && r.status(now: at)["sound"] == nil)
                    tick(25)
                    check("around: the music that gave way to the call is not told as stopping during it", told.count == 6)
                    sounding = []; tick()
                    check("around: the call's end; the music that stopped before it is not told again", told.count == 7 && kinds(6) == ["call"] && change(6).hasSuffix("the call ended"))
                    sounding = [music]; for _ in 0..<6 { tick() }
                    sounding = [music, zoom]; tick(); tick(25); sounding = [music]; tick()
                    check("around: music playing through a call: its end is not a stop", told.count == 10 && kinds(9) == ["call"] && change(9).hasSuffix("the call ended")
                          && !(told[9]["state"] as? String ?? "").contains("stopped"))
                    for _ in 0..<6 { tick() }
                    check("around: and the music is told anew after it", told.count == 11 && change(10).hasSuffix("sound output started, from Music"))
                    sounding = []; tick(); tick(25); sounding = [zoom]; tick(); tick(); sounding = []; tick()
                    check("around: a stop before a call is still in the state after it", told.count == 14 && (told[13]["state"] as? String ?? "").contains("it stopped"))
                    var n = told.count
                    state.onBattery = true; state.thermal = 2; tick()
                    check("around: two changes at once are one look", told.count == n + 1 && kinds(n) == ["charger", "heat"] && change(n).contains("the charger was unplugged; ") && change(n).hasSuffix("the Mac's heat went from nominal to serious"))
                    state.onBattery = false; tick(); state.onBattery = true; tick()
                    check("around: a charger in and out again is two looks: no gap", told.count == n + 3 && change(n + 1).hasSuffix("the charger was plugged in"))
                    state.warning = 1; tick(); state.pressure = 2; tick(); state.lowPowerMode = true; tick()
                    check("around: macOS's battery warning, memory pressure and low power mode, each a look", told.count == n + 6 && kinds(n + 3) == ["battery warning"] && kinds(n + 4) == ["memory"] && kinds(n + 5) == ["low power mode"])
                    n = told.count
                    r.busy = true; state.lowPowerMode = false; tick(); tick(); state.thermal = 0; tick()
                    check("around: nothing during a request", told.count == n)
                    r.busy = false; tick()
                    check("around: what changed meanwhile comes when it ends, with its times", told.count == n + 1 && kinds(n) == ["low power mode", "heat"] && change(n).contains("low power mode was switched off"))
                    r.hiding = Hiding(spot: .init(part: .head, anchor: .zero, host: nil), words: "", since: at); state.lowPowerMode = true; tick(); r.hiding = nil
                    r.speaking = true; tick(); r.speaking = false
                    check("around: while it hides or speaks it waits too", told.count == n + 1); tick()
                    check("around: and then comes", told.count == n + 2)
                    r.presenting = true; state.lowPowerMode = false; tick(); r.presenting = false
                    check("around: a shared screen does not hold a look", told.count == n + 3)
                    r.eventTurn = 3; r.spokeSinceLook = true; tick()
                    check("around: a look waits for an event turn", told.count == n + 3); r.eventTurn = nil; tick()
                    check("around: the user speaking is a look", told.count == n + 4 && kinds(n + 3) == ["spoke"])
                    r.cameBackAt = at; tick()
                    check("around: so is the screen being unlocked", told.count == n + 5 && change(n + 4).hasSuffix("the user unlocked the Mac"))
                    r.lastAnswered = at; r.petted(now: at); r.shaken(now: at); r.petted(now: at); r.eventTurn = nil
                    r.shakeUntil = .distantPast  // End the simulated pause before unrelated scenarios.
                    r.remarks = [Remark(at: at, what: "a later remark")]
                    tick()
                    check("a delayed look never attaches the shake to another remark", r.remarks.last?.after.contains(where: { $0.contains("shook") }) == false)
                    r.remarks = []
                    check("around: a stroke and a shake are told as plain facts, once each, in the user's language", told.count == n + 6 && kinds(n + 5) == ["stroked", "shook"]
                          && change(n + 5).contains("the user stroked you; ") && change(n + 5).hasSuffix("the user shook you") && told[n + 5]["language"] as? String == "en" && r.touches.isEmpty)
                    pass(date(3, 16, 30).timeIntervalSince(at))
                    check("around: quiet hours beginning is a look, and the state says so", told.last.map { ($0["change"] as? String ?? "").hasSuffix("quiet hours began") && ($0["state"] as? String ?? "").contains(" (quiet hours);") } == true)
                    n = told.count
                    r.slept = true; r.wokeAt = at; state.thermal = 1; tick()
                    check("around: macOS's wake is one look, with what changed at the same time", told.count == n + 1 && kinds(n) == ["woke", "heat"])
                    tick(125)
                    check("around: a long gap with nothing sensed and no sleep announced is a wake too", told.count == n + 2 && change(n + 1).hasSuffix("nothing was sensed for 2 min: the Mac slept or the app was paused"))
                    r.slept = true; tick(125); tick(125)
                    check("around: during a sleep macOS announced, gaps are not wakes", told.count == n + 2)
                    r.wokeAt = at; tick()
                    check("around: its wake notice is, once", told.count == n + 3 && kinds(n + 2) == ["woke"] && change(n + 2).hasSuffix("the Mac woke from sleep")); n += 1
                    tick(30); r.slept = true; tick(40); r.wokeAt = at; tick()
                    check("around: a second sleep soon after is a wake of its own", told.count == n + 3 && change(n + 2).hasSuffix("the Mac woke from sleep"))
                    n = told.count; pass(3600)
                    check("around: an hour with nothing changing brings no look by itself", told.count == n)
                    r.lookAgain(inMinutes: 2, now: at); pass(110)
                    check("around: its own time has not come", told.count == n); pass(15)
                    check("around: the time it chose brings a look", told.count == n + 1 && kinds(n) == ["own"] && change(n).hasSuffix("the time you chose to look again") && r.nextLook == nil)
                    r.lookAgain(inMinutes: 0.2, now: at); r.busy = true; pass(60)
                    check("around: an own look during a request waits", told.count == n + 1); r.busy = false; tick()
                    check("around: and comes after it", told.count == n + 2 && kinds(n + 1) == ["own"])
                    r.lookAgain(inMinutes: nil, now: at); pass(600)
                    check("around: no time chosen: no own look", told.count == n + 2)
                    r.busy = true; for i in 0..<25 { state.lowPowerMode = i % 2 == 0; tick() }; r.busy = false; tick()
                    check("around: a long wait tells every change", told.count == n + 3 && change(n + 2).components(separatedBy: "; ").count == 25)
                    pass(date(3, 7).addingTimeInterval(86400 + 60).timeIntervalSince(at))
                    check("around: quiet hours ending is a look", told.last.map { ($0["change"] as? String ?? "").hasSuffix("quiet hours ended") } == true)
                    // The weather, for what it wears: first known, or a new sky outside, is a look; the same sky is not.
                    // Revocation must clear old information before a look can use it.
                    let prefsBeforeWeather = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
                    let disabledCount = told.count
                    r.weather = Weather(temperature: 3, sky: "overcast", daytime: true); tick()
                    check("around: a disabled forecast cannot leak into one last look", told.count == disabledCount && r.weather == nil)
                    var weatherPrefs = prefsBeforeWeather
                    weatherPrefs["weatherLooks"] = true
                    weatherPrefs["city"] = "Lviv"
                    UserDefaults.standard.setVolatileDomain(weatherPrefs, forName: UserDefaults.argumentDomain)
                    r.weatherCapability.poll(r, now: at)
                    let w0 = told.count
                    r.weather = Weather(temperature: 3, sky: "overcast", daytime: true); tick()
                    r.weather = Weather(temperature: 2, sky: "overcast", daytime: true); tick()
                    r.weather = Weather(temperature: 2, sky: "snow", daytime: true); let skyState = r.aroundText(now: at); tick()
                    check("around: the weather first known is a look, a new sky outside is another, the same sky again is none",
                          told.count == w0 + 2 && kinds(w0) == ["weather"] && change(w0).hasSuffix("the weather outside is known: outside 3 °C, overcast")
                          && kinds(w0 + 1) == ["weather"] && change(w0 + 1).hasSuffix("the weather outside is now snow") && skyState.contains("weather: outside 2 °C, snow"))
                    // Away at night (the night when no quiet hours are set; nobody at the Mac), a new sky brings no look, and the next
                    // look sees it in the state (to save tokens).
                    let present = r.userPresent
                    let nightAt = Calendar.current.date(bySettingHour: 2, minute: 0, second: 0, of: at)!.addingTimeInterval(86400)
                    pass(nightAt.timeIntervalSince(at)); r.userPresent = { false }; let w1 = told.count
                    r.weather = Weather(temperature: 1, sky: "rain", daytime: false); tick()
                    let nightSilent = !told.suffix(from: w1).contains { ($0["change"] as? String ?? "").contains("weather outside") }
                    r.userPresent = present; r.weather = Weather(temperature: 1, sky: "fog", daytime: false); tick()
                    check("around: away at night a new sky is no look; at the Mac at night it is", nightSilent
                          && told.suffix(from: w1).contains { ($0["change"] as? String ?? "").hasSuffix("the weather outside is now fog") })
                    UserDefaults.standard.setVolatileDomain(prefsBeforeWeather, forName: UserDefaults.argumentDomain)
                    r.weatherCapability.poll(r, now: at)
                    // A holiday today: from the calendars the user ticked only, a look once a day, "today" in the state.
                    UserDefaults.standard.set("h1", forKey: "holidayCalendars")
                    var askedFor: Set<String> = ["none yet"]
                    r.holidaysOn = { _, ids in askedFor = ids; return ids.isEmpty ? [] : nil }      // no access yet: nothing kept, tried again
                    tick(); let noAccess = r.aroundText(now: at)
                    r.holidaysOn = { _, ids in askedFor = ids; return ids.contains("h1") ? ["Christmas Day"] : [] }
                    let h0 = told.count; tick(); let dayState = r.aroundText(now: at); tick()
                    let onceOnly = told.count == h0 + 1, tickedAsked = askedFor
                    UserDefaults.standard.set("", forKey: "holidayCalendars"); tick(); let untickedState = r.aroundText(now: at)
                    UserDefaults.standard.removeObject(forKey: "holidayCalendars"); r.holidaysOn = nil
                    check("around: a holiday in a ticked calendar is a look once, and \"today\" in its state; untick the calendar and it is gone",
                          !noAccess.contains("today:") && onceOnly && kinds(h0) == ["holiday"] && change(h0).hasSuffix("today is Christmas Day") && tickedAsked == ["h1"]
                          && dayState.contains("today: Christmas Day (a holiday, from the user's calendar)") && askedFor.isEmpty && !untickedState.contains("today:"))
                    check("holidays: only all-day events, each name once, cut to 60 characters, three at most",
                          MacTools.holidayNames([("New Year", true), ("Standup", false), ("New Year", true), (String(repeating: "x", count: 80), true), ("  ", true), ("A", true), ("B", true)])
                          == ["New Year", String(repeating: "x", count: 60), "A"])
                    n = told.count
                    r.lookAgain(inMinutes: 1, now: at)
                    r.engine = "local"; state.lowPowerMode.toggle(); pass(120); r.engine = "cloud"; tick()
                    check("around: nothing on the local engine, an own look due meanwhile is gone, and back on the cloud it may look again",
                          told.count == n + 1 && kinds(n) == ["start"] && change(n).hasSuffix("you can look around again") && r.nextLook == nil)
                    var b = told.count
                    r.applyLook(["type": "looked", "id": r.aroundId, "skip": ["low power mode", "Heat", "own"], "look": 10], now: at)
                    let skips = r.lookSkips, lowBefore = r.rhythm.kindsToday["low power mode"] ?? 0, chargerBefore = r.rhythm.kindsToday["charger"] ?? 0
                    state.lowPowerMode.toggle(); tick(); state.lowPowerMode.toggle(); tick()
                    let heldBack = told.count == b
                    state.onBattery.toggle(); tick()
                    check("around: kinds its last look chose to skip wait for its next look, which a change it didn't skip brings, with what waited; macOS's warnings can't be skipped",
                          skips == ["low power mode"] && heldBack && told.count == b + 1 && kinds(b) == ["low power mode", "charger"] && change(b).components(separatedBy: "; ").count == 3 && r.lookSkips.isEmpty)
                    check("around: what waited is counted for the user's rhythm as it happened, once",
                          r.rhythm.kindsToday["low power mode"] == lowBefore + 2 && r.rhythm.kindsToday["charger"] == chargerBefore + 1)
                    b = told.count
                    r.applyLook(["type": "looked", "id": r.aroundId, "skip": ["low power mode", "heat"], "look": 10], now: at)
                    state.lowPowerMode.toggle(); tick(); state.thermal = state.thermal == 2 ? 1 : 2; tick()
                    check("around: macOS's warning wakes it whatever it skipped", told.count == b + 1 && kinds(b) == ["low power mode", "heat"])
                    b = told.count
                    r.applyLook(["type": "looked", "id": r.aroundId, "skip": ["low power mode"], "look": 10], now: at)
                    for _ in 0..<45 { state.lowPowerMode.toggle(); tick() }
                    state.onBattery.toggle(); tick()
                    check("around: past its border of 40 waiting changes the oldest go", told.count == b + 1 && change(b).components(separatedBy: "; ").count == 41 && change(b).contains("the charger was"))
                    n = told.count
                    r.applyLook(["type": "looked", "id": r.aroundId, "skip": ["charger"], "look": 0.2], now: at)
                    state.onBattery.toggle(); tick(); let waitedForOwn = told.count == n; pass(15)
                    check("around: and its own chosen time always brings it", waitedForOwn && told.count == n + 1 && kinds(n) == ["charger", "own"])
                    n = told.count - 1      // the checks below count from the last look
                    r.online = false; state.lowPowerMode.toggle(); tick(); for _ in 0..<2 { r.slept = true; r.wokeAt = at; tick() }; r.online = true; tick()
                    check("around: a wake while offline is told when looks come back, the latest only", told.count == n + 2 && kinds(n + 1) == ["woke", "start"]
                          && change(n + 1).components(separatedBy: "woke from sleep").count == 2)
                    let sender = r.testSend; r.testSend = nil; state.lowPowerMode.toggle(); tick(); r.testSend = sender; tick()
                    check("around: offline or with no helper the same, and nothing piles up for later", told.count == n + 3 && !told.suffix(3).contains { ($0["change"] as? String ?? "").contains("low power") })
                    // Its answer, applied: what the body does, when it looks again, a gesture, a face, words.
                    giveTestPastimes(); r.reduceMotion = { false }
                    var sent: [[String: Any]] = []; let teller = r.testSend; r.testSend = { sent.append($0); teller?($0) }
                    let id = r.aroundId, day = date(3, 12), night = date(3, 22)
                    r.lookApplied = id; r.applyLook(["type": "looked", "id": id - 1, "then": ["kite"], "look": 5], now: day)
                    r.applyLook(["type": "looked", "id": id, "none": true, "reason": "cap"], now: day)
                    check("look answer: not one older than a look already applied, nor one that brought nothing", r.drift == nil && r.nextLook == nil)
                    r.busy = true; r.applyLook(["type": "looked", "id": id, "then": ["Kite"], "look": 5, "scene": "coffee", "words": "Battery low."], now: day); tick()
                    check("look answer: while the user is busy with it, it waits", r.drift == nil && r.nextLook == nil && r.lookAnswer != nil)
                    r.busy = false; tick()
                    check("look answer: and is applied once they are not, its moment gone: no gesture, and its words wait for the next request",
                          r.drift == ["kite"] && r.nextLook == at.addingTimeInterval(300) && r.lookAnswer == nil && r.askedMood == nil && r.text.isEmpty
                          && r.heldUnasked.last?.contains("held for the user being busy") == true && r.heldUnasked.last?.contains("Battery low.") == true && r.lookDone.count == 1 && r.lookDone[0].hasSuffix("at a look around you chose to carry on with kite"))
                    r.lookAnswer = ["type": "looked", "id": id - 1, "then": ["coffee"]]; tick()
                    check("look answer: a waiting answer older than one applied is dropped", r.lookAnswer == nil && r.drift == ["kite"])
                    r.pastime = ("coffee", day, day.addingTimeInterval(8))
                    r.receive(["type": "looked", "id": id, "kinds": ["own"], "then": ["kite", "puddle"], "rest": 45, "face": "happy smile", "why": "a song with a beat, but they are working"])
                    check("look answer: from the helper, then= is what the body carries on with, a pastime outside it ends at its round's end, the face shows, and no look= is no time to look again",
                          r.drift == ["kite", "puddle"] && r.driftRest == 45 && r.pastime?.name == "coffee" && r.pastimeNext == "look" && r.expression(at: Date())?.mouth == .smile && r.nextLook == nil)
                    check("look answer: what it chose for its body goes to the conversation, its own why first",
                          r.lookDone.count == 2 && r.lookDone[1].hasSuffix("at a look around you (why: a song with a beat, but they are working) chose to carry on with kite, puddle, resting 45 s between"))
                    r.applyLook(["type": "looked", "id": id, "then": ["kite", "puddle"], "rest": 10], now: day)
                    r.applyLook(["type": "looked", "id": id, "scene": "", "dropped": 2, "why": "music: dancing"], now: day)
                    check("look answer: a new rest alone is a new choice; scenes it named but does not have are told beside its why",
                          r.lookDone.count == 4 && r.lookDone[2].hasSuffix("chose to carry on with kite, puddle, resting 10 s between")
                          && r.lookDone[3].hasSuffix("(why: music: dancing) named 2 scenes or things to wear you do not have, which were left out"))
                    r.applyLook(["type": "looked", "id": id, "then": ["kite", "puddle"], "rest": 10, "why": "the same"], now: day)
                    check("look answer: the same choice again is nothing new to tell", r.lookDone.count == 4)
                    // What it wears is its look's choice: told to the conversation, kept across a restart.
                    UserDefaults.standard.set("h1", forKey: "holidayCalendars")
                    r.holidaysOn = { _, ids in ids.contains("h1") ? ["Test holiday"] : [] }
                    r.applyLook(["type": "looked", "id": id, "wear": ["umbrella", "Hat"]], now: day)
                    let wearing = r.outfit, wearState = r.aroundText(now: day)
                    let keptWear = (try? Data(contentsOf: Model.bodyFile)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["wear"] as? [String]
                    r.applyLook(["type": "looked", "id": id, "why": "nothing new"], now: day); let kept = r.outfit
                    r.outfit = Outfit(); r.restoreBody(now: day); let restored = r.outfit
                    r.applyLook(["type": "looked", "id": id, "wear": [String]()], now: day)
                    check("look answer: holiday outfit is its own choice (wear=), told to the conversation and in its state, kept across a restart; none said keeps it, wear=\"\" takes it all off",
                          wearing == Outfit(things: ["hat", "umbrella"]) && wearState.contains("wearing: hat (since ") && wearState.contains(", umbrella (since ") && keptWear == ["hat", "umbrella"] && kept == wearing && restored == wearing
                          && r.outfit == Outfit() && r.lookDone.count == 6 && r.lookDone[4].hasSuffix("chose to wear hat and umbrella") && r.lookDone[5].hasSuffix("chose to wear nothing")
                          && r.aroundText(now: day).contains("wearing: nothing") && r.status(now: day)["wearing"] == "nothing")
                    // Facts for a day dressed up: since when it wears a thing; what it took off today, when,
                    // and whether a shake brought that look. Kept across a restart; the next day it is gone.
                    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE d MMM HH:mm"
                    r.applyLook(["type": "looked", "id": id, "kinds": ["spoke"], "wear": ["hat"]], now: day)
                    r.applyLook(["type": "looked", "id": id, "kinds": ["weather"], "wear": ["hat", "umbrella"]], now: day.addingTimeInterval(240))
                    let sinceState = r.aroundText(now: day.addingTimeInterval(300))
                    let offAt = day.addingTimeInterval(600)
                    r.applyLook(["type": "looked", "id": id, "kinds": ["stroked", "shook"], "wear": [String]()], now: offAt)
                    let offState = r.aroundText(now: offAt.addingTimeInterval(60))
                    r.tookOff = nil; r.wornSince = [:]; r.restoreBody(now: offAt); let offKept = r.aroundText(now: offAt.addingTimeInterval(120))
                    let nextDay = r.aroundText(now: offAt.addingTimeInterval(86_400))
                    r.applyLook(["type": "looked", "id": id, "kinds": ["weather"], "wear": ["umbrella"]], now: offAt); r.applyLook(["type": "looked", "id": id, "kinds": ["weather"], "wear": [String]()], now: offAt)
                    let notShaken = r.aroundText(now: offAt)
                    check("look answer: its state says since when it wears a thing, and what it took off today, when, and whether a shake brought that look; kept across a restart, gone the next day",
                          sinceState.contains("wearing: hat (since \(f.string(from: day))), umbrella (since \(f.string(from: day.addingTimeInterval(240))))") && offState.contains("wearing: nothing")
                          && offState.contains("took off today: hat, umbrella at \(Model.hourMinute.string(from: offAt)), at a look after the user shook you")
                          && offKept.contains("took off today: hat, umbrella at") && !nextDay.contains("took off today")
                          && notShaken.contains("took off today: umbrella at") && !notShaken.contains("shook you"))
                    // Costumes: wear="new" has one made, counted as unasked; one at a time; on the cloud;
                    // when it comes, it is put on in place of the rest's last, and the conversation hears of it.
                    r.lookDone = []; sent = []; r.outfit = Outfit(things: ["umbrella"])
                    r.applyLook(["type": "looked", "id": id, "kinds": ["own"], "wearNew": "a red Santa coat and a hat"], now: day)
                    let wornAsk = sent.last { $0["type"] as? String == "write_worn" }
                    r.applyLook(["type": "looked", "id": id, "kinds": ["own"], "wearNew": "an elf cap"], now: day.addingTimeInterval(60))
                    check("costume: a look's wear=\"new\" has it made, what it wears kept meanwhile; not a second while one is made",
                          wornAsk?["wanted"] as? String == "a red Santa coat and a hat" && wornAsk?["character"] as? String == CharacterPack.chosen.id && wornAsk?["wearing"] as? [String] == ["umbrella"]
                          && sent.filter { $0["type"] as? String == "write_worn" }.count == 1 && r.outfit == Outfit(things: ["umbrella"])
                          && r.lookDone.first?.hasSuffix("began having a new thing to wear made: a red Santa coat and a hat") == true && r.lookDone.last?.contains("still being made") == true)
                    r.wornMade(["type": "worn_made", "id": (wornAsk?["id"] as? Int ?? 0) + 1, "name": "stray"], now: day.addingTimeInterval(1))
                    r.outfit = Outfit(things: ["hat", "umbrella"])
                    let sentBeforeMade = sent.count, oldSanta = "\(CharacterPack.chosen.id)/idle umbrella santa-hat"; r.filmFresh.insert(oldSanta)
                    r.wornMade(["type": "worn_made", "id": wornAsk?["id"] as? Int ?? 0, "name": "santa-hat", "off": ["hat"], "tokens": 900, "criticTokens": 100], now: day.addingTimeInterval(1))
                    check("costume: once made, what each character can wear is asked for again, so one of the user's own characters shows it at once; films of an earlier thing of its name are forgotten",
                          sent[sentBeforeMade...].contains { $0["type"] as? String == "characters" } && !r.filmFresh.contains(oldSanta))
                    check("costume: once made it is worn in place of what sat on its spot, with since when, kept across a restart, and the conversation hears its name; an answer to another is not taken",
                          r.outfit == Outfit(things: ["umbrella", "santa-hat"]) && r.wornSince["santa-hat"] != nil && r.wornMaking == nil && r.lookDone.last?.contains("kept among its things as \"santa-hat\"") == true
                          && ((try? Data(contentsOf: Model.bodyFile)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["wear"] as? [String]) == ["umbrella", "santa-hat"])
                    r.applyLook(["type": "looked", "id": id, "kinds": ["weather"], "wear": ["santa-hat", "umbrella"]], now: day.addingTimeInterval(90))
                    check("character ids: small letters, digits and dashes, 2 to 30, a letter first", ["octopus", "my-cat2", "ab"].allSatisfy(CharacterText.valid)
                          && !["Octopus", "my-Cat", "a_b", "a", "-x", "1abc", "a b", "a/b", String(repeating: "a", count: 31), "ы-кіт"].contains(where: CharacterText.valid))
                    check("costume: a look naming the same things in another order changes nothing", r.outfit == Outfit(things: ["umbrella", "santa-hat"]))
                    r.unread = true; r.text = "an answer"; r.moveLine("You were just updated.", "Updated.")
                    check("its own line while an answer waits unread: not shown, its facts held for the next request", r.text == "an answer" && r.heldUnasked.last?.contains("You were just updated.") == true)
                    r.unread = false; r.text = ""
                    r.applyLook(["type": "looked", "id": id, "kinds": ["own"], "wearNew": "a crown"], now: day.addingTimeInterval(120))
                    let crownAsk = sent.last { $0["type"] as? String == "write_worn" }
                    r.wornMade(["type": "worn_made", "id": crownAsk?["id"] as? Int ?? 0, "none": true], now: day.addingTimeInterval(1))
                    r.engine = "local"; r.applyLook(["type": "looked", "id": id, "kinds": ["own"], "wearNew": "a scarf"], now: day.addingTimeInterval(180)); r.engine = "cloud"
                    check("costume: one that can't be made is told, and nothing changes; none on the local engine",
                          crownAsk?["wanted"] as? String == "a crown" && r.outfit == Outfit(things: ["umbrella", "santa-hat"]) && r.lookDone.contains { $0.contains("(a crown) could not be made") }
                          && sent.filter { $0["type"] as? String == "write_worn" }.count == 2 && r.lookDone.last?.contains("local engine") == true)
                    r.applyLook(["type": "looked", "id": id, "kinds": ["own"], "wearNew": "a scarf"], now: day.addingTimeInterval(240))
                    let scarf = sent.last { $0["type"] as? String == "write_worn" }
                    r.applyLook(["type": "looked", "id": id, "kinds": ["own"], "wearNew": "a bell"], now: day.addingTimeInterval(240 + Model.wornLost + 1))
                    check("costume: one the helper never answers is given up after a while", scarf?["wanted"] as? String == "a scarf" && sent.last { $0["type"] as? String == "write_worn" }?["wanted"] as? String == "a bell")
                    let sAsk = sent.last { $0["type"] as? String == "write_worn" }
                    r.wornFor = "someone-else"; r.wornMade(["type": "worn_made", "id": sAsk?["id"] as? Int ?? 0, "name": "bell"], now: day.addingTimeInterval(1))
                    check("costume: made for another character than the one now chosen, it is kept for it, not put on", !r.outfit.things.contains("bell") && r.lookDone.last?.contains("for the character it was then") == true)
                    UserDefaults.standard.removeObject(forKey: "holidayCalendars"); r.holidaysOn = nil
                    // Settings lists the things made for the chosen character, with what each says it is; one removed there is gone
                    // for good and comes off if it is on. Only a made one can be removed.
                    let madeHere = Model.madeWornFolder(CharacterPack.chosen.id)
                    try? FileManager.default.createDirectory(at: madeHere, withIntermediateDirectories: true)
                    try? #"worn = { name: "santa hat", about: "a red hat with a white bobble", on: "head", draw() {} };"#.write(to: madeHere.appending(path: "santa-hat.js"), atomically: true, encoding: .utf8)
                    try? "worn = {};".write(to: madeHere.appending(path: "crown.js"), atomically: true, encoding: .utf8)
                    try? "x".write(to: madeHere.appending(path: "notes.txt"), atomically: true, encoding: .utf8)
                    try? "x".write(to: madeHere.appending(path: "bad name.js"), atomically: true, encoding: .utf8)
                    let outside = madeHere.deletingLastPathComponent().appending(path: "crown.js")
                    try? "x".write(to: outside, atomically: true, encoding: .utf8)
                    Model.madeWornSeen = [:]      // files put there by hand, as the helper would
                    let listed = Model.madeWorn(CharacterPack.chosen.id)
                    try? "worn = {};".write(to: madeHere.appending(path: "scarf.js"), atomically: true, encoding: .utf8)
                    let beforeAnswer = Model.madeWorn(CharacterPack.chosen.id).map(\.name); r.receive(["type": "worn_made", "id": -1, "none": true])
                    check("costume: the list of made ones is kept a moment, and read again once the helper says one was made",
                          !beforeAnswer.contains("scarf") && Model.madeWorn(CharacterPack.chosen.id).map(\.name).contains("scarf"))
                    try? FileManager.default.removeItem(at: madeHere.appending(path: "scarf.js")); Model.madeWornSeen = [:]
                    r.outfit = Outfit(things: ["umbrella", "santa-hat"]); r.wornSince["santa-hat"] = day; sent = []
                    let filmsHere = madeHere.deletingLastPathComponent().appending(path: "films-test", directoryHint: .isDirectory), savedCache = r.filmCache
                    r.filmCache = FilmCache(folder: filmsHere)
                    let dressedKey = "\(CharacterPack.chosen.id)/idle umbrella santa-hat", plainKey = "\(CharacterPack.chosen.id)/idle umbrella"
                    r.filmCache.write(dressedKey, ["x": 1]); r.filmCache.write(plainKey, ["x": 1]); r.filmFresh.formUnion([dressedKey, plainKey]); r.filmAsked[9_999] = dressedKey
                    let removed = r.removeWorn("santa-hat")
                    check("costume: the made ones are listed with what each is; one removed is gone for good and comes off; nothing else can be removed",
                          listed.map(\.name) == ["crown", "santa-hat"] && listed.last?.about == "a red hat with a white bobble" && listed.first?.about == ""
                          && removed && !FileManager.default.fileExists(atPath: madeHere.appending(path: "santa-hat.js").path) && r.outfit == Outfit(things: ["umbrella"]) && r.wornSince["santa-hat"] == nil
                          && sent.contains { $0["type"] as? String == "characters" } && !r.removeWorn("umbrella") && !r.removeWorn("../crown") && !r.removeWorn("santa-hat")
                          && Model.madeWorn(CharacterPack.chosen.id).map(\.name) == ["crown"] && Model.madeWorn("../made-worn/\(CharacterPack.chosen.id)").isEmpty
                          && FileManager.default.fileExists(atPath: outside.path))
                    check("costume: films drawn with a removed thing are forgotten, on disk and on their way, so a new one of that name is drawn afresh; others stay",
                          r.filmFresh.contains(plainKey) && !r.filmFresh.contains(dressedKey) && r.filmAsked[9_999] == nil
                          && (try? FileManager.default.contentsOfDirectory(atPath: filmsHere.path))?.count == 1)
                    r.filmCache = savedCache
                    try? FileManager.default.removeItem(at: madeHere.deletingLastPathComponent())
                    r.wornMaking = nil; r.outfit = Outfit()
                    r.lookDone = []
                    r.applyLook(["type": "looked", "id": id, "then": [String](), "look": 7.5], now: day)
                    check("look answer: then=\"\" is a rest, a then= with no rest= has none, and look= is when it looks again", r.drift == [] && r.driftRest == 0 && r.nextLook == day.addingTimeInterval(450)
                          && r.lookDone == [r.lookDone.first ?? ""] && r.lookDone.first?.hasSuffix("at a look around you chose to rest") == true)
                    r.lookDone = []
                    r.applyLook(["type": "looked", "id": id, "scene": "kite", "words": "Your battery is nearly empty.", "why": "the battery is at 4%"], now: day)
                    check("look answer: a gesture plays at once and words go with it, neither undoing the other, and both are told to the conversation, as one look, with its why",
                          r.pastimeNow == "kite" && r.text == "Your battery is nearly empty." && r.resultShownUntil != nil && !r.busy && r.lookDone.count == 1
                          && r.lookDone[0].hasSuffix("at a look around you (why: the battery is at 4%) played your scene \"kite\"; said: \"Your battery is nearly empty.\""))
                    // Design "Learning scenes from use": a gesture it chose is kept with its remarks, so what the user does after it is seen.
                    let spokeAt = r.lastRemark
                    check("look answer: a gesture with words is one remark, with its scene named", r.remarks.last?.what.hasSuffix(", playing your scene \"kite\"") == true && !r.remarks.contains { $0.acted == true })
                    r.actedOut("played your scene \"sneeze\"", now: day.addingTimeInterval(5)); r.reacted("stroked", now: day.addingTimeInterval(65))
                    check("a scene kept with the remarks takes what the user did after it, and doesn't count as speaking", r.remarks.last?.after == ["stroked 1 min after"] && r.lastRemark == spokeAt
                          && r.paceText(now: day.addingTimeInterval(70)).contains("your last remarks and scenes:"))
                    for i in 0..<5 { r.actedOut("played your scene \"hop \(i)\"", now: day.addingTimeInterval(Double(80 + i))) }
                    check("scenes kept with the remarks don't crowd its words out: the last few of each are kept", r.remarks.filter { $0.acted == true }.count == Model.remarksKept
                          && r.remarks.contains { $0.what.hasSuffix(", playing your scene \"kite\"") } && r.remarks.last?.what == "played your scene \"hop 4\"")
                    r.applyLook(["type": "looked", "id": id, "scene": "coffee"], now: day)
                    check("look answer: a gesture never cuts off a scene already playing", r.pastimeNow == "kite" && r.lookDone.count == 1)
                    r.askedMood = nil; r.text = "An answer being read"
                    r.applyLook(["type": "looked", "id": id, "words": "Rain soon.", "why": "clouds coming"], now: day)
                    check("look answer: words never cover what is open; they wait for the next request, with its why", r.text == "An answer being read"
                          && r.heldUnasked.last?.contains("at a look around you (why: clouds coming) wanted to say: \"Rain soon.\"") == true && r.lookDone.count == 1)
                    r.text = ""
                    r.applyLook(["type": "looked", "id": id, "scene": "kite", "words": "Late again."], now: night)
                    check("look answer: in quiet hours no words and no gesture", r.askedMood == nil && r.text.isEmpty && r.heldUnasked.last?.contains("held for quiet hours") == true
                          && r.heldUnasked.last?.contains("Late again.") == true && r.lookDone.count == 1)
                    let weekly = Boredom.drawEvery; Boredom.drawEvery = 0      // these test drawing itself, many in a day; the weekly border has its own test
                    r.applyLook(["type": "looked", "id": id, "scene": "new"], now: day); r.applyLook(["type": "looked", "id": id, "scene": "nothing-it-has"], now: day)
                    // The earlier environmental tests leave a simulated heat warning.
                    state = MacState()
                    r.macState = state
                    r.macState.thermal = 2
                    _ = r.resourceBudget.update(r.macState, active: false, now: at)
                    let beforePause = r.performId
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a quiet idea"], now: day)
                    check("a hot Mac defers only background drawing without consuming a slot",
                          r.reflection == nil && r.performId == beforePause && r.scenesText(now: day).contains("conserve resources"))
                    r.macState = state
                    _ = r.resourceBudget.update(state, active: false, now: at + 10)
                    check("optional drawing stays deferred during thermal recovery", r.reflectionPause != nil)
                    _ = r.resourceBudget.update(state, active: false, now: at + 61)
                    check("optional drawing resumes on stable normal readings", r.reflectionPause == nil)
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "spins an umbrella"], now: day)
                    check("look answer: a new scene it starts drawing by itself is marked unasked, to be paid from the day's allowance",
                          sent.last { $0["type"] as? String == "write_scene" }?["unasked"] as? Bool == true)
                    check("look answer: a new scene goes to the scene writer; nothing to draw, or a name it lacks, is nothing and is not told",
                          sent.filter { $0["type"] as? String == "write_scene" }.map { $0["wanted"] as? String ?? "" } == ["spins an umbrella"] && r.lookDone.count == 2 && r.lookDone[1].hasSuffix("began drawing a new scene for later: spins an umbrella"))
                    let umbrella = r.performId
                    // In a turn of its own (an event) a new scene is unasked too; in an answer to the user it is not.
                    let drawnBefore = sent.count
                    r.awaiting = nil; r.busy = true; r.turn += 1; r.eventTurn = r.turn; r.take(stage: ["scene": "new", "what": "a spin"], now: day)
                    r.awaiting = nil; r.turn += 1; r.eventTurn = nil; r.take(stage: ["scene": "new", "what": "a hop"], now: day)
                    r.busy = false; r.awaiting = nil
                    check("stage: a new scene in a turn of its own is marked unasked, one in an answer to the user is not",
                          sent.dropFirst(drawnBefore).filter { $0["type"] as? String == "write_scene" }.map { $0["unasked"] as? Bool } == [true, false])
                    check("foreground work gets the writer before optional preparation", r.reflectionPause != nil)
                    let foreground = r.performId
                    sent = []; r.input = "why did you say that"; r.submit()
                    let request = sent.first { $0["looks"] != nil }
                    check("look answer: what its looks did goes with the next request, once", (request?["looks"] as? [String])?.count == 2 && r.lookDone.isEmpty)
                    r.receive(["type": "done", "ok": true, "turn": r.turn])
                    check("a conversation can finish while the background drawing is pending", r.reflection?.id == umbrella && r.setAside[umbrella] == true)
                    r.sceneArrived(id: umbrella, ["none": true, "interrupted": true], now: day)
                    check("a stopped drawing releases its slot", r.reflection == nil && r.boredom.drawingResult == .interrupted)
                    r.sceneArrived(id: foreground, ["none": true, "interrupted": true], now: day)
                    check("background preparation is available when foreground work finishes", r.reflectionPause == nil)
                    let lostWorker = Model()
                    lostWorker.drawingAsked[2] = ("test", day, nil)
                    lostWorker.drawingWaited.insert(2)
                    lostWorker.setAside[2] = true
                    lostWorker.abandonSceneJobs()
                    check("helper loss clears pending work and frees the writer", lostWorker.reflectionPause == nil &&
                          lostWorker.drawingWaited.isEmpty && lostWorker.setAside.isEmpty)
                    r.lookDone = []; r.askPerformer("a twirl", asked: true, unasked: true, now: day)
                    r.receive(["type": "scene", "id": r.performId, "none": true, "spent": true])
                    check("scene: one not drawn because the day's tokens for now were spent is told to the conversation, and waited for no more",
                          r.awaiting == nil && r.lookDone.last?.contains("could not draw the new scene \"a twirl\": the day's tokens for now were spent") == true)
                    // Scenes: a remark goes with a scene it has, or none, so nothing new is
                    // drawn with words; one drawn by itself is counted for the day; a full sketchbook needs one named to let go.
                    let writes = { sent.filter { $0["type"] as? String == "write_scene" }.count }, writesBefore = writes()
                    UserDefaults.standard.removeObject(forKey: "scenesDrawn"); UserDefaults.standard.removeObject(forKey: "scenesDrawnDay")      // counted at acceptance on the simulated clock
                    r.lookDone = []; r.awaiting = nil; r.askedMood = nil; r.text = ""
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a bow", "words": "Hello there."], now: day)
                    check("scenes: none is drawn at a look with words, and its next looks are told why", writes() == writesBefore && r.scenesText(now: day).contains("your last new scene was not begun: a new scene is drawn only at a look with no words"))
                    r.text = ""; r.resultShownUntil = nil; r.awaiting = nil; r.askedMood = nil
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a bow"], now: day)
                    let begun = r.scenesText(now: day)
                    r.sceneArrived(id: r.performId, ["script": "scene = { }", "film": ["name": "bow", "about": "does a bow", "when": "any", "fps": 15, "seconds": 1, "frames": (0..<15).map { i in [["r", Double(i), 0, 1, 1, "#ffffff", 1]] }]], now: day)
                    check("scenes: one at a look with nothing to say is drawn, and each look is told how many it drew today, once it is there",
                          writes() == writesBefore + 1 && begun.contains("drew 0 new") && !begun.contains("not begun") && r.scenesText(now: day).contains("drew 1 new by yourself today") && r.scenesText(now: day.addingTimeInterval(86_400)).contains("drew 0 new"))
                    r.awaiting = nil; r.performance = nil
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a hop"], now: day); r.sceneArrived(id: r.performId, ["none": true], now: day)
                    check("scenes: one that could not be drawn is not counted", writes() == writesBefore + 2 && r.scenesText(now: day).contains("drew 1 new by yourself today"))
                    let fillerName = { (i: Int) in "filler " + String(UnicodeScalar(UInt8(97 + i / 26))) + String(UnicodeScalar(UInt8(97 + i % 26))) }
                    var filler = 0
                    while !r.book.full, filler < 200 { r.book.add(name: fillerName(filler), about: "", when: [], script: "x"); filler += 1 }
                    r.awaiting = nil; r.performance = nil
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a leap"], now: day)
                    r.awaiting = nil
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a leap", "retire": "no such scene"], now: day)
                    check("scenes: when they are full, none is drawn without one of its own named to let go", writes() == writesBefore + 2 && r.scenesText(now: day).contains("of \(Sketchbook.most) made (full)")
                          && r.scenesText(now: day).contains("your scenes are full"))
                    r.awaiting = nil
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a leap", "retire": fillerName(5)], now: day)
                    let leapId = r.performId
                    r.sceneArrived(id: leapId, ["script": "scene = { }", "tokens": 9000, "criticTokens": 3000,
                               "film": ["name": "leap", "about": "does a leap", "when": "any", "fps": 15, "seconds": 1, "frames": (0..<15).map { i in [["r", Double(i), 0, 1, 1, "#ffffff", 1]] }]], now: day)
                    check("scenes: one named to let go makes room for the new one, and its cost is told to later looks",
                          writes() == writesBefore + 3 && r.book.named(fillerName(5)) == nil && r.book.named(fillerName(0)) != nil && r.book.named("leap") != nil && r.book.made == Sketchbook.most
                          && r.scenesText(now: day).contains("the last one drawn cost 12000 tokens") && r.scenesText(now: day).contains("drew 2 new") && r.sceneRetire.isEmpty)
                    for i in 0..<filler { r.book.remove(fillerName(i)) }; r.book.remove("leap"); r.book.remove("bow"); r.lookDone = []; r.awaiting = nil; r.text = ""
                    // Design "Learning scenes from use": one asked for while another plays is drawn and kept, not thrown away; one
                    // of its own made scenes can be let go alone; each look is told how often each made scene has played.
                    let playingNow = (id: 4242, asked: true, at: day); r.awaiting = playingNow
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a twirl"], now: day)
                    let asideId = r.performId, drawnAside = writes() == writesBefore + 4 && r.setAside[asideId] == true && r.awaiting?.id == 4242
                    r.sceneArrived(id: asideId, ["script": "scene = { }", "film": ["name": "twirl", "about": "does a twirl", "when": "any", "fps": 15, "seconds": 1, "frames": (0..<15).map { i in [["r", Double(i), 0, 1, 1, "#ffffff", 1]] }]], now: day)
                    check("scenes: one asked for while another plays is drawn and kept for later, what plays is left alone, and its looks hear what became of it",
                          drawnAside && r.book.named("twirl") != nil && r.awaiting?.id == 4242 && r.lookDone.last?.hasSuffix("drew the new scene it began, kept as \"twirl\"") == true)
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a hop"], now: day); let firstAside = r.performId
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a skip"], now: day)
                    let oneAtATime = writes() == writesBefore + 5 && r.performId == firstAside
                    let asideLog = UsageLog(file: FileManager.default.temporaryDirectory.appending(path: "ca-aside-\(UUID().uuidString).jsonl")), logBefore = r.usageLog; r.usageLog = asideLog
                    let asideArgued = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
                    UserDefaults.standard.setVolatileDomain(asideArgued.merging(["debug": true]) { _, new in new }, forName: UserDefaults.argumentDomain)
                    r.sceneArrived(id: firstAside, ["none": true, "spent": true,
                        "timing": ["queue_ms": 0, "write_ms": 810, "render_ms": 31, "repair_ms": 45, "review_ms": 211,
                                   "repairs": 1, "review_pass": 1, "review_reject": 1, "review_unseen": 0,
                                   "writer_init_ms": 57, "writer_reused": 1, "writer_cached": 920, "writer_output": 132, "why": "private", "tokens": 999]], now: day)
                    check("visual review counts survive the log allowlist", asideLog.entries().contains {
                        $0["kind"] as? String == "timing" && $0["review_pass"] as? Int == 1 &&
                        $0["review_reject"] as? Int == 1 && $0["review_unseen"] as? Int == 0
                    })
                    check("writer timing keeps only the numeric measurements", asideLog.entries().contains {
                        $0["kind"] as? String == "timing" && $0["queue_ms"] as? Int == 0 && $0["write_ms"] as? Int == 810 &&
                        $0["render_ms"] as? Int == 31 && $0["review_ms"] as? Int == 211 && $0["repair_ms"] as? Int == 45 &&
                        $0["writer_init_ms"] as? Int == 57 && $0["writer_reused"] as? Int == 1 && $0["writer_cached"] as? Int == 920 && $0["writer_output"] as? Int == 132 &&
                        $0["repairs"] as? Int == 1 && $0["why"] == nil && $0["tokens"] == nil
                    })
                    UserDefaults.standard.setVolatileDomain(asideArgued, forName: UserDefaults.argumentDomain); r.usageLog = logBefore
                    let spentLogged = asideLog.entries().contains { $0["event"] as? String == "performance" && $0["kind"] as? String == "allowance spent" }
                    r.applyLook(["type": "looked", "id": id, "scene": "new", "what": "a skip"], now: night)
                    check("scenes: such drawings come one at a time, never in quiet hours, and a spent one is told to its looks",
                          oneAtATime && spentLogged && writes() == writesBefore + 5 && r.lookDone.contains { $0.hasSuffix("could not draw the new scene it began: the day's tokens for now were spent") })
                    r.awaiting = nil; r.book.played("twirl"); r.book.played("twirl")
                    check("scenes: each look is told how often each made scene has played", r.scenesText(now: day).contains("times each made scene has played: twirl 2"))
                    r.applyLook(["type": "looked", "id": id, "retire": "twirl"], now: day)
                    let letGo = !r.book.kept.contains { $0.name == "twirl" } && !r.book.scenes.contains { $0.name == "twirl" } && r.lookDone.last?.hasSuffix("let go of your scene \"twirl\"") == true
                    r.applyLook(["type": "looked", "id": id, "retire": "no such scene"], now: day)
                    let refusedTold = r.scenesText(now: day).contains("\"no such scene\" can't be let go")
                    r.applyLook(["type": "looked", "id": id], now: day)
                    check("scenes: a look may let one of its own go without drawing another, without inventing a user rejection; one it can't is told once",
                          letGo && refusedTold && !r.scenesText(now: day).contains("can't be let go"))
                    Boredom.drawEvery = weekly
                    r.lookDone = []; r.sceneRefused = nil; r.letGoRefused = nil
                    r.lookDone = []; r.testSend = teller
                    // Marked urgent at a look macOS's warning brought: it appears in quiet hours too, shown, not spoken.
                    r.awaiting = nil      // the new scene asked for above is not coming
                    r.applyLook(["type": "looked", "id": id, "kinds": ["sound"], "urgent": true, "words": "Loud music."], now: night)
                    check("urgent: honoured only at a look a warning brought", r.waitingNotices.isEmpty && r.text.isEmpty && r.heldUnasked.last?.contains("Loud music.") == true)
                    r.text = "An answer not read yet."; r.unread = true
                    var alerts: [String] = []; r.onAlert = { alerts.append($0) }
                    r.applyLook(["type": "looked", "id": id, "kinds": ["heat"], "urgent": true, "scene": "kite", "words": "The Mac is very hot."], now: night)
                    r.notify(now: night); let card = r.notices.first
                    check("urgent: in quiet hours its gesture plays and its words come as a card under the \"!\", not spoken, over nothing the user has open",
                          card?.urgent == true && card?.title == "The Mac is very hot." && alerts == ["silent: The Mac is very hot."] && r.text == "An answer not read yet." && r.unread && r.pastimeNow == "kite")
                    r.acknowledge(); r.askedMood = nil; r.onAlert = nil; r.clearAnswer(); r.unread = false
                    check("urgent: one click closes it", r.notices.isEmpty)
                    UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "weatherLooks": false, "quietFrom": 16, "quietTo": 7, "urgentAppear": false], forName: UserDefaults.argumentDomain)
                    r.applyLook(["type": "looked", "id": id, "kinds": ["heat"], "urgent": true, "words": "Hot again."], now: night)
                    check("urgent: with \"Appear if urgent\" off it waits like the rest", r.waitingNotices.isEmpty && r.notices.isEmpty && r.heldUnasked.last?.contains("Hot again.") == true)
                    UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "weatherLooks": false, "quietFrom": 16, "quietTo": 7], forName: UserDefaults.argumentDomain)
                    r.drift = ["kite"]; r.lookAnswer = ["type": "looked", "id": r.aroundId, "then": ["kite"]]; r.engine = "local"; tick()
                    check("look answer: with no looks possible, the body rests, and no answer waits", r.drift == nil && r.lookAnswer == nil)
                    r.engine = "cloud"; tick()
                    let e = Model(); e.testDeliver = { _ in }; e.testSend = { _ in }
                    e.happened("stroked", "You were stroked."); let k = e.turn
                    e.receive(["type": "delta", "text": "Hey!", "turn": k]); e.receive(["type": "done", "ok": true, "turn": k])
                    check("around: an event turn's end is not the user speaking", !e.spokeSinceLook && !e.busy)
                    e.input = "what time is it"; e.submit(); e.receive(["type": "done", "ok": true, "turn": e.turn])
                    check("around: a request's end is", e.spokeSinceLook)
                    e.spokeSinceLook = false; e.input = "set a timer for five minutes"; e.submit(); e.receive(["type": "done", "ok": true, "quick": "timer", "turn": e.turn])
                    check("around: so is a request the quick lane answered", e.spokeSinceLook)
                    UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "followUp": 60.0, "screenshotOffers": false, "selectedText": false, "dueAlerts": false, "whisper": false,
                        "weatherLooks": false, "city": "Lviv"], forName: UserDefaults.argumentDomain)
                }

                let m = Model(); m.testDeliver = { _ in }
                var apps: [Sound.App] = []
                m.sense = { apps }; m.readMac = { MacState(battery: 15, onBattery: true) }
                var t = date(6, 23, 10)
                @MainActor func look() { t = t.addingTimeInterval(3); m.notice(now: t) }
                look(); check("by night, on a low battery, it is as before", m.mood(at: t.addingTimeInterval(5)) == .idle && m.outfit == Outfit())
                apps = [A(bundle: "com.apple.Music", playing: true, recording: false)]; for _ in 0..<10 { look() }
                check("and with music playing: no trigger in code, what the body does is its look's", m.mood(at: t.addingTimeInterval(5)) == .idle && m.pastime == nil)
                m.busy = true; check("work comes first", m.mood(at: t.addingTimeInterval(5)) == .thinking); m.busy = false
                apps = []; look()
                let now = Date().addingTimeInterval(10)      // past the arrival
                m.petted(now: now); check("stroked, it is pleased for a moment", m.mood(at: now.addingTimeInterval(1)) == .petted && m.mood(at: now.addingTimeInterval(4)) != .petted)
                m.shaken(now: now); check("shaken, it is dizzy for a while", m.mood(at: now.addingTimeInterval(3)) == .dizzy && m.mood(at: now.addingTimeInterval(5)) != .dizzy)
                m.shakeUntil = .distantPast  // End the simulated pause before unrelated scenarios.
                UserDefaults.standard.setVolatileDomain(["weatherLooks": false, "language": "en", "speak": false, "wake": false], forName: UserDefaults.argumentDomain)
                t = date(1, 14); look(); check("nothing in code dresses it: in winter it wears what its looks chose, nothing yet", m.outfit == Outfit())

                var asked: [String] = []
                let rain = Weather(temperature: 8, sky: "rain", daytime: true)
                m.weatherNow = { asked.append($0); return rain }
                t = date(6, 14); look(); check("the city isn't sent unless the weather is switched on", asked.isEmpty)
                UserDefaults.standard.setVolatileDomain(["weatherLooks": true, "city": "Lviv", "language": "en", "speak": false, "wake": false], forName: UserDefaults.argumentDomain)
                look(); try? await Task.sleep(for: .milliseconds(150)); look()
                check("switched on, the weather is asked for its looks, which choose what it wears: nothing in code puts it on", asked == ["Lviv"] && m.weather == rain && m.outfit == Outfit())
                for _ in 0..<20 { look() }; check("asking only every half hour", asked.count == 1)
                t = t.addingTimeInterval(1800); look(); try? await Task.sleep(for: .milliseconds(150)); check("then again", asked.count == 2)
                UserDefaults.standard.setVolatileDomain(["weatherLooks": false, "language": "en", "speak": false, "wake": false], forName: UserDefaults.argumentDomain)
                look(); check("switched off, the weather is forgotten", m.weather == nil)
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-performance": when it acts, what it accepts, keeping and forgetting. No model is called.
    // Films: scenes made from scripts by the helper, played as frames (Film.swift).
    static func film(_ args: [String]) {
        if args.count == 5, args[1] == "--render-film" {      // <film.json> <out.png> <seconds in>: one frame, as the mascot's window shows it
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: args[2])), let film = Film(try? JSONSerialization.jsonObject(with: data)) else { print("Not a film: \(args[2])"); exit(2) }
            let r = ImageRenderer(content: FilmView(shapes: film.frame(at: Double(args[4]) ?? 0)).background(Color(white: 0.93))); r.scale = 2
            guard let cg = r.cgImage, let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]), (try? png.write(to: URL(fileURLWithPath: args[3]))) != nil else { exit(1) }
            exit(0)
        }
        guard args.count == 2, args[1] == "--selftest-film" else { return }
        Task { @MainActor in
            let prefs: [String: Any] = ["speak": false, "wake": false, "language": "en", "followUp": 60.0, "screenshotOffers": false, "selectedText": false, "dueAlerts": false, "whisper": false, "instant": true, "performances": true, "seasonalHat": false, "weatherLooks": false, "character": "octopus"]
            UserDefaults.standard.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
            var wrong = 0
            func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
            func raw(seconds: Double = 2, fps: Double = 15, frames: Int? = nil, loop: Bool = false, shapes: [Any] = [["r", 0, 0, 1, 1, "#ffffff", 1]]) -> [String: Any] {
                // each frame is told apart by where its rectangle is; from frame 60 on they start again at 0, as a film keeps no
                // box past 64 units (a longer one had empty frames, so a check "at now" failed at some seconds of the clock)
                ["name": "x", "fps": fps, "seconds": seconds, "loop": loop, "frames": (0..<(frames ?? Int(seconds * 15))).map { i in shapes.isEmpty ? [] : [["r", Double(i % 60), 0, 1, 1, "#ffffff", 1]] + shapes.dropFirst() }]
            }
            func x(_ shapes: [Film.Shape]?) -> Double { (shapes?.first { $0.kind == .rect }?.box.minX).map { Double($0) } ?? -1 }
            let good = Film(raw())
            check("a film is read; one that doesn't repeat holds its last picture", good?.frames.count == 30 && x(good?.frame(at: 0)) == 0 && x(good?.frame(at: 1)) == 15 && x(good?.frame(at: 99)) == 29 && x(good?.frame(at: -1)) == 0)
            check("one that repeats goes round", x(Film(raw(loop: true))?.frame(at: 3)) == 15 && x(good?.frame(at: 3, round: true)) == 15)
            check("a film of the wrong length or speed, an empty one, or anything else is refused",
                  Film(raw(frames: 29)) == nil && Film(raw(fps: 60)) == nil && Film(raw(seconds: 99)) == nil && Film(raw(shapes: [])) == nil && Film("film") == nil && Film(nil) == nil)
            let odd: [Any] = [["r", 0, 0, 1, 1, "#ffffff", 1], ["s", 0.5], ["s", 7], ["r", 0, 0, 1, 1, "red", 1], ["r", Double.nan, 0, 1, 1, "#ffffff", 1], ["r", 0, 0, -1, 1, "#ffffff", 1], ["r", 0, 0, 1, 1, "#ffffff", 7], ["x", 0, 0, 1, 1, "#ffffff", 1], "rm -rf ~",
                              ["l", [[0, 0]], "#ffffff", 0.25], ["l", [[0, 0], [1, 1]], "#ffffff", 0.25], ["e", 1, 1, 2, 2, "#00ff00", 0.5]]
            check("only well-formed shapes are kept", Film(raw(shapes: odd))?.frames.first?.map(\.kind) == [.rect, .shadow, .line, .oval])
            check("a frame holds no more than the limit", Film(raw(shapes: Array(repeating: ["r", 0, 0, 1, 1, "#ffffff", 1], count: 2000)))?.frames.first?.count == Film.perFrame)
            // a quiet film: its picture changes only every fifth frame
            let quiet = Film(["fps": 15, "seconds": 2, "loop": true, "frames": (0..<30).map { i in [["r", Double(i / 5), 0, 1, 1, "#ffffff", 1]] }])
            func near(_ a: Double?, _ b: Double) -> Bool { abs((a ?? -9) - b) < 0.001 }
            check("a film is drawn again only when its picture changes", near(quiet?.wait(from: 0), 5.0 / 15) && near(quiet?.wait(from: 0.2), 5.0 / 15 - 0.2) && near(quiet?.wait(from: 1.9), 0.1)
                  && near(Film(raw(shapes: [["r", 0, 0, 1, 1, "#ffffff", 1]]))?.wait(from: 0), 1.0 / 15))
            let still = Film(["fps": 15, "seconds": 2, "frames": Array(repeating: [["r", 0, 0, 1, 1, "#ffffff", 1]], count: 30)])
            check("a still film, or one holding its last picture, is looked at once a second", near(still?.wait(from: 0.5), 1) && near(good?.wait(from: 50), 1))
            // The room a scene script may draw in (bridge/player.mjs: x -8 to 24, y -11 to 11, in units of 9 points, the
            // creature at x 0 to 16) must all be inside the mascot's own window, or a kite or a butterfly is cut off.
            let unit = 9.0, left = 8 + Mascot.room, top = 78 + Mascot.above, wide = 160 + 2 * Mascot.room, tall = 180 + Mascot.above
            check("the mascot's own window shows the whole room a scene may draw in", left >= 8 * unit && wide - left >= 24 * unit && top >= 11 * unit && tall - top >= 11 * unit
                  && StageView.size.width >= wide && StageView.size.height >= tall)
            check("a film of shadows alone shows nothing and is refused", Film(["fps": 15, "seconds": 1, "frames": Array(repeating: [["s", 1]], count: 15)]) == nil)

            var sent: [[String: Any]] = []
            let m = Model(); m.testSend = { sent.append($0) }
            @MainActor func asks() -> [[String: Any]] { sent.filter { $0["type"] as? String == "film" } }
            @MainActor func arrive(_ film: Any?, ok: Bool = true) { m.receive(["type": "film", "id": asks().last?["id"] as? Int ?? -1, "ok": ok, "film": film as Any]) }
            // The real time, moved back to the first second of a six-second round: the idle film here goes round with
            // the clock, and its late frames draw off the stage, so at a chance moment it would show nothing.
            let now = Date(timeIntervalSinceReferenceDate: (Date().timeIntervalSinceReferenceDate / 6).rounded(.down) * 6 - 5)
            check("a mood with no film yet asks for it once, and nothing shows meanwhile",
                  m.filmShapes(for: .idle, at: now).isEmpty && m.filmShapes(for: .idle, at: now).isEmpty && asks().count == 1 && asks().last?["scene"] as? String == "idle" && asks().last?["character"] as? String == "octopus")
            m.receive(["type": "film", "id": -5, "ok": true, "film": raw()])
            check("a film nobody asked for is ignored", m.films.isEmpty)
            arrive(raw(seconds: 6, loop: true))
            check("when the film has come, the mood is drawn from it and goes round with the clock", !m.filmShapes(for: .idle, at: now).isEmpty && asks().count == 1
                  && x(m.filmShapes(for: .idle, at: Date(timeIntervalSinceReferenceDate: 600))) == 0 && x(m.filmShapes(for: .idle, at: Date(timeIntervalSinceReferenceDate: 601))) == 15)
            giveTestPastimes()
            m.perform(Performance(name: "juggling", mood: .pastime, seconds: 7), now: now)
            let waiting = x(m.filmShapes(for: .pastime, at: now))
            check("while another mood's film is on its way, it stands as in idle", waiting >= 0 && asks().last?["scene"] as? String == "juggling")
            arrive(raw(seconds: 7))
            check("a pastime plays from when it began", x(m.filmShapes(for: .pastime, at: now.addingTimeInterval(2))) == 30 && x(m.filmShapes(for: .pastime, at: now)) == 0)
            // A gesture it was asked for has played, and later its body picks the same scene by itself. It is drawn
            // going round from its own start, not held on the gesture's last picture; and it is the scene the body picked.
            m.reduceMotion = { false }
            m.pastime = ("juggling", now.addingTimeInterval(20), now.addingTimeInterval(34)); m.pastimeRound = 2
            let secondRound = x(m.filmShapes(for: .pastime, at: now.addingTimeInterval(29)))
            m.pastime = ("kite", now.addingTimeInterval(40), now.addingTimeInterval(49))
            _ = m.filmShapes(for: .pastime, at: now.addingTimeInterval(40)); let drawnAs = asks().last?["scene"] as? String
            m.passTime(now: now.addingTimeInterval(40))
            check("after a gesture it was asked for, the same scene picked by its body goes round from its own start, and another one is drawn as itself",
                  secondRound == 30 && drawnAs == "kite" && m.askedMood == nil && m.pastimeNow == "kite")
            m.pastime = nil; m.pastimeRound = 0; m.askedMood = (.pastime, "juggling", now, now.addingTimeInterval(7))     // as before, for what follows
            // What it wears goes with every scene: a mood, a tired face, a pastime. What a scene leaves off,
            // because it uses that spot itself, is the player's (covers, player-run.mjs).
            m.outfit = Outfit(things: ["hat", "sunglasses"])
            _ = m.filmShapes(for: .idle, at: now); let idle = asks().last
            _ = m.filmShapes(for: .tired, at: now); let tired = asks().last?["worn"] as? [String]
            let wasAsked = m.askedMood; m.askedMood = nil
            m.pastime = ("sitting", now, now.addingTimeInterval(9))
            _ = m.filmShapes(for: .pastime, at: now); let sitting = asks().last
            // No hat number goes with it: the hat reports its own top to what sits over it (player-run.mjs).
            check("what it wears is asked for with every scene, a pastime too",
                  idle?["worn"] as? [String] == ["hat", "sunglasses"] && (idle?["given"] as? [String: Any])?["hat"] == nil && tired == ["hat", "sunglasses"]
                  && sitting?["scene"] as? String == "sitting" && sitting?["worn"] as? [String] == ["hat", "sunglasses"])
            arrive(raw(seconds: 9, shapes: [["r", 1, 2, 3, 4, "#123456", 1]])); let dressed = m.filmShapes(for: .pastime, at: now)
            m.outfit = Outfit(things: ["umbrella"]); let meanwhile = m.filmShapes(for: .pastime, at: now), newAsk = asks().last { $0["scene"] as? String == "sitting" }
            check("an outfit just changed: a discarded outfit is never used as the fallback",
                  !dressed.isEmpty && meanwhile != dressed && meanwhile == m.filmShapes(for: .idle, at: now) && newAsk?["worn"] as? [String] == ["umbrella"])
            m.pastime = nil; m.askedMood = wasAsked
            m.outfit = Outfit()
            m.input = "thanks"; m.submit(); m.receive(["type": "stage", "scene": "", "face": "happy smile heart"]); m.receive(["type": "done", "ok": true, "stopped": false, "error": ""])
            _ = m.filmShapes(for: .idle, at: Date())
            let given = asks().last?["given"] as? [String: Any]
            check("a reply's expression is asked for with the mood: eyes, mouth and sign", given?["eyes"] as? String == "happy" && given?["mouth"] as? String == "smile" && given?["sign"] as? String == "heart" && asks().last?["worn"] as? [String] == ["sign"])
            m.expression = nil
            // The judge's first face: shown at once; the reply's own stage line replaces it, an empty face too.
            m.input = "goodnight"; m.submit(); m.receive(["type": "stage", "face": "closed zzz", "early": true])
            let early = m.expression?.face, wasEarly = m.earlyFace != nil
            m.receive(["type": "stage", "scene": "", "face": ""])
            let replaced = m.expression == nil && m.earlyFace == nil
            m.receive(["type": "done", "ok": true, "stopped": false, "error": ""])
            m.input = "goodnight"; m.submit(); m.receive(["type": "stage", "face": "closed zzz", "early": true]); m.receive(["type": "stage", "scene": "", "face": "happy smile"])
            let own = m.expression?.face == Expression("happy smile")
            m.receive(["type": "done", "ok": true, "stopped": false, "error": ""])
            m.input = "goodnight"; m.submit(); m.receive(["type": "stage", "face": "closed zzz", "early": true]); m.receive(["type": "done", "ok": true, "stopped": false, "error": ""])
            check("the judge's first face shows at once, and the reply's own face, an empty one or the reply's end replaces it",
                  early == Expression("closed zzz") && wasEarly && replaced && own && m.expression == nil && m.earlyFace == nil)
            m.expression = nil
            let n = asks().count
            _ = m.filmShapes(for: .error, at: now); arrive(nil, ok: false)
            check("a film that can't be made isn't asked for again at once, and idle stands in", m.films["octopus/error"] == nil && !m.filmShapes(for: .error, at: now).isEmpty && asks().count == n + 1 && !m.filmShapes(for: .error, at: now.addingTimeInterval(Film.retry + 1)).isEmpty && asks().count == n + 2)
            _ = m.filmShapes(for: .asking, at: now); arrive(["fps": 15, "seconds": 2, "frames": "nonsense"])
            check("a film that isn't one is not kept", m.films["octopus/asking"] == nil)
            check("the window is told when the picture next changes, and nothing while there is no film", m.filmWait(for: .idle, at: now) != nil && m.filmWait(for: .asking, at: now) == nil)
            check("while it acts out a scene, the stage has it", m.filmShapes(for: .performing, at: now).isEmpty)
            for i in 0..<(Film.kept + 5) { m.filmAsked[9000 + i] = "k\(i)"; m.receive(["type": "film", "id": 9000 + i, "ok": true, "film": raw()]) }
            check("no more than a set number of films are kept", m.films.count == Film.kept && m.films["k0"] == nil && m.films["k\(Film.kept + 4)"] != nil)
            let off = asks().count
            UserDefaults.standard.setVolatileDomain(prefs.merging(["character": "alpaca"]) { $1 }, forName: UserDefaults.argumentDomain)
            check("another character is drawn from its own scripts", m.filmShapes(for: .idle, at: now).isEmpty && asks().count == off + 1 && asks().last?["character"] as? String == "alpaca" && asks().last?["scene"] as? String == "idle")
            UserDefaults.standard.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
            do {    // films from the last run show at once at the next start, and are still drawn afresh
                let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TMPDIR"] ?? NSTemporaryDirectory()).appending(path: "ca-films-\(ProcessInfo.processInfo.processIdentifier)")
                var first: [[String: Any]] = []
                let a = Model(); a.testSend = { first.append($0) }; a.filmCache = FilmCache(folder: folder)
                _ = a.filmShapes(for: .idle, at: now)
                a.receive(["type": "film", "id": first.last?["id"] as? Int ?? -1, "ok": true, "film": raw(seconds: 6, loop: true)])
                var second: [[String: Any]] = []
                let b = Model(); b.testSend = { second.append($0) }; b.filmCache = FilmCache(folder: folder)
                let atOnce = b.filmShapes(for: .idle, at: now)
                check("a film from the last run shows at once at the next start, and is asked for afresh once", !atOnce.isEmpty && second.filter { $0["type"] as? String == "film" }.count == 1 && { _ = b.filmShapes(for: .idle, at: now); return second.filter { $0["type"] as? String == "film" }.count == 1 }())
                try? "not a film".write(to: folder.appending(path: "octopus_idle.json"), atomically: true, encoding: .utf8)
                let c = Model(); c.testSend = { _ in }; c.filmCache = FilmCache(folder: folder)
                check("a spoiled copy is not shown", c.filmShapes(for: .idle, at: now).isEmpty && FilmCache(folder: folder).read("../../etc/passwd") == nil)
                // The very first start shows the film the app ships with; the user's own copy comes first.
                try? FileManager.default.removeItem(at: folder)
                let fresh = Model(); fresh.testSend = { _ in }; fresh.filmCache = FilmCache(folder: folder, shipped: FilmCache.inApp)
                let shippedNow = !fresh.filmShapes(for: .idle, at: now).isEmpty
                let inApp = (try? FileManager.default.contentsOfDirectory(atPath: FilmCache.inApp?.path ?? "")) ?? []
                let everyShipped = shippedListed().compactMap { $0["id"] as? String }.allSatisfy { inApp.contains("\($0)_idle.json") && inApp.contains("\($0)_appearing.json") }
                let dressed = Model(); dressed.testSend = { _ in }; dressed.lastRemark = nil; dressed.remarks = []; dressed.filmCache = FilmCache(folder: folder, shipped: FilmCache.inApp); dressed.outfit = Outfit(things: ["umbrella"])      // no remark of earlier tests showing
                var dressedShows = !dressed.filmShapes(for: .idle, at: now).isEmpty
                if let umbrella = Film(raw(seconds: 9, loop: true)) {      // one dressing of it there, a new one asked for: that one shows, not the plain
                    // Two things this pack can wear (an earlier test may leave a scripted pack that wears only its own).
                    let pack = CharacterPack.chosen, two = pack.scripted == nil ? ["umbrella", "sunglasses"] : Array(pack.wornScripts.sorted().prefix(2))
                    let one = two.first ?? "umbrella"
                    dressed.films = [:]; dressed.filmLooked = []; dressed.remember(umbrella, as: "octopus/idle \(one)"); dressed.outfit = Outfit(things: two.count == 2 ? two : ["umbrella", "sunglasses"])
                    let notRead = dressed.filmShapes(for: .idle, at: now).count == 1 && dressed.films["octopus/idle"] == nil
                    if let plain = Film(raw(seconds: 9, loop: true, shapes: [["r", 0, 0, 1, 1, "#ffffff", 1], ["r", 2, 2, 1, 1, "#ffffff", 1], ["r", 4, 4, 1, 1, "#ffffff", 1]])) { dressed.remember(plain, as: "octopus/idle") }
                    let wearsTwo = pack.scripted == nil || two.count == 2      // else nothing is worn here, and the plain scene is the right one
                    dressedShows = dressedShows && notRead && (!wearsTwo || dressed.filmShapes(for: .idle, at: now).count == 1)
                }
                FilmCache(folder: folder).write("octopus/idle", raw(seconds: 9, loop: true))
                let ownFirst = FilmCache(folder: folder, shipped: FilmCache.inApp).read("octopus/idle")?.seconds == 9 && FilmCache(folder: nil, shipped: FilmCache.inApp).read("octopus/idle")?.seconds != 9
                try? FileManager.default.removeItem(at: folder)
                let parts = [("shipped", shippedNow), ("dressed", dressedShows), ("every", everyShipped), ("own first", ownFirst)].filter { !$0.1 }.map { $0.0 }
                check("at the very first start the app's own idle and arrival films show, for every shipped character, until the helper's come, also wearing something; the user's own copy first" + (parts.isEmpty ? "" : " (failed: \(parts.joined(separator: ", ")))"), parts.isEmpty)
            }
            print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }

    // The sketchbook: scenes written as scripts for the user, their verdicts, and the lessons from them.
    static func sketchbook(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-sketchbook" else { return }
        Task { @MainActor in
            let prefs: [String: Any] = ["speak": false, "wake": false, "language": "en", "followUp": 60.0, "screenshotOffers": false, "selectedText": false, "dueAlerts": false, "whisper": false, "instant": true, "performances": true, "seasonalHat": false, "weatherLooks": false, "character": "octopus"]
            UserDefaults.standard.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
            var wrong = 0
            func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
            let folder = URL(fileURLWithPath: ProcessInfo.processInfo.environment["TMPDIR"] ?? NSTemporaryDirectory()).appending(path: "ca-sketchbook-\(UUID().uuidString)")
            check("new independent sketchbook", !FileManager.default.fileExists(atPath: folder.path))
            let b = Sketchbook(folder: folder); b.open("octopus")
            do {
                let refs = Sketchbook(folder: folder); refs.open("source-test")
                for name in ["guitar", "kite", "drums"] {
                    _ = refs.add(name: name, about: "playing " + name, when: ["any"], script: name)
                }
                check("a matching older scene is an example, never an automatic replay",
                      refs.examples(for: "playing guitar on stage") == ["drums", "guitar"] &&
                      refs.examples(for: "playing guitar", excluding: "guitar") == ["kite", "drums"] &&
                      refs.examples(for: "playing outside") == ["kite", "drums"])
                let library = Sketchbook(folder: nil)
                library.open("associations")
                _ = library.add(name: "confetti", about: "tosses paper", when: ["any"], occasions: "milestone reached, successful deployment", script: "paper")
                for id in ["wave", "yawn"] { _ = library.add(name: id, about: id, when: ["any"], script: id) }
                check("a different action for the same occasion can borrow a relevant example",
                      library.examples(for: "celebrate a successful deployment") == ["yawn","paper"] &&
                      library.examples(for: "celebrate a successful deployment", excluding: "paper") == ["wave","yawn"])
                refs.played("kite")
                check("playing a scene does not imply approval", refs.comparison == nil)
                _ = refs.use("kite", for: "goodbye", on: true)
                check("an assigned performance can illustrate a correction", refs.comparison == "kite")
                _ = refs.use("kite", for: "goodbye", on: false)
                _ = refs.reject("guitar", reason: "grip")
                check("a rejected script cannot become a reference", refs.examples(for: "guitar") == ["kite", "drums"])
            }
            let first = b.add(name: "Guitar", about: "strums a guitar", when: ["any", "weekly"], script: "scene = 1")
            check("a new scene goes in and stays, with a plain name and known times only", first?.name == "guitar" && first?.state == .kept && first?.when == ["any"] && first?.about == "strums a guitar")
            check("a scene with no proper name or no script is not taken", b.add(name: "rm -rf ~", about: "", when: [], script: "x") == nil && b.add(name: "ok", about: "", when: [], script: "") == nil && b.add(name: "big", about: "", when: [], script: String(repeating: "x", count: 70_000)) == nil)
            check("its scenes are what it goes by; nothing is judged yet", b.examples == ["scene = 1"] && b.judged.isEmpty)
            check("a new one of a kept name gets a name of its own", b.add(name: "guitar", about: "another", when: [], script: "scene = 2")?.name == "guitar two" && b.named("guitar")?.script == "scene = 1")
            check("one taken out is no longer shown, but stays to learn from, with its reason", b.reject("guitar two", reason: "too busy") && b.named("guitar two") == nil && b.judged.contains { $0["verdict"] as? String == "rejected" && $0["reason"] as? String == "too busy" })
            b.add(name: "kite", about: "flies a kite", when: ["sunny"], occasions: "a windy walk", script: "scene = 3")
            b.add(name: "swing", about: "swings", when: [], script: "scene = 4", retire: "kite")
            check("a scene named to let go stays while there is room", b.named("kite") != nil && b.named("swing") != nil); b.remove("swing")
            for _ in 0..<9 { b.played("kite") }
            check("a scene shown many times stays", b.named("kite")?.shown == 9)
            check("a scene it made keeps what it suits", b.named("kite")?.occasions == "a windy walk" && b.kept.contains { $0.occasions == "a windy walk" })
            b.setLessons("1. I keep props small.\n")
            let again = Sketchbook(folder: folder); again.open("octopus")
            check("it is all there after a restart, each character with its own", again.scenes.map { [$0.name, $0.state.rawValue, $0.script, $0.reason, "\($0.shown)"] } == b.scenes.map { [$0.name, $0.state.rawValue, $0.script, $0.reason, "\($0.shown)"] } && again.lessons == "1. I keep props small." && { again.open("alpaca"); return again.scenes.isEmpty && again.lessons.isEmpty }() && { again.open("../x"); return again.character == "alpaca" }())
            do {   // One scene that can't be read: the others stay, and the file as it was is kept aside.
                let torn = folder.appending(path: "torn.json"), names = { (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] }
                try? Data(#"{"scenes":[{"name":"kite","script":"a"},{"name":7},{"name":"drums","script":"b"}],"lessons":"small props"}"#.utf8).write(to: torn)
                let t = Sketchbook(folder: folder); t.open("torn")
                check("one unreadable scene doesn't take the others with it, and the file is kept aside",
                      t.scenes.map(\.name) == ["kite", "drums"] && t.lessons == "small props" && names().contains { $0.hasPrefix("torn.json.bad-") } && names().contains("torn.json"))
                try? Data("not a book".utf8).write(to: folder.appending(path: "broken.json"))
                let k = Sketchbook(folder: folder); k.open("broken"); _ = k.add(name: "kite", about: "", when: [], script: "a")
                check("a book that can't be read at all is kept aside, never written over", names().contains { $0.hasPrefix("broken.json.bad-") } && k.scenes.count == 1)
            }
            _ = b.use("guitar", for: "goodbye", on: true)
            for i in 0..<(Sketchbook.most + 5) { b.add(name: "s \(["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"][i % 10])\(["k", "l", "m", "n", "o", "p", "q"][i / 10])", about: "", when: [], script: "x") }
            check("the book has a limit, and a scene a moment uses is never the one let go", b.scenes.count == Sketchbook.most && b.named("guitar") != nil)

            // Through the conversation.
            var sent: [[String: Any]] = []
            let m = Model(); m.testSend = { sent.append($0) }
            @MainActor func of(_ type: String) -> [[String: Any]] { sent.filter { $0["type"] as? String == type } }
            @MainActor func stage(_ said: String, _ line: [String: Any]) { m.input = said; m.submit(); m.receive(["type": "stage"].merging(line) { $1 }); m.receive(["type": "done", "ok": true, "stopped": false, "error": ""]) }
            @MainActor func new(_ said: String, _ what: String, wait: Bool = true) { stage(said, ["scene": "new", "what": what].merging(wait ? ["wait": true] : [:]) { $1 }) }
            func film(_ name: String, seconds: Double = 4) -> [String: Any] { ["name": name, "about": "does \(name)", "when": "any", "fps": 15, "seconds": seconds, "frames": (0..<Int(seconds * 15)).map { i in [["r", Double(i), 0, 1, 1, "#ffffff", 1]] }] }
            @MainActor func answer(_ more: [String: Any]) { m.receive(["type": "scene", "id": of("write_scene").last?["id"] as? Int ?? -1].merging(more) { $1 }) }
            new("play a guitar", "plays a little guitar")
            let asked = of("write_scene").last
            check("a new scene in the stage line goes to the scene writer, with only what to draw; nothing waits for it", asked?["wanted"] as? String == "plays a little guitar" && asked?["character"] as? String == "octopus"
                  && asked?["known"] == nil && asked?["invent"] == nil && of("write_ready").isEmpty)
            answer(["script": "scene = { }", "film": film("Guitar")])
            let later = Date().addingTimeInterval(2)
            check("a new scene plays on the stage from its film and stays in the sketchbook", m.mood(at: later) == .performing && m.sceneNow(at: later) != nil && m.book.named("guitar")?.state == .kept && m.book.named("guitar")?.shown == 1)
            check("when it is over the stage is free again", m.sceneNow(at: Date().addingTimeInterval(5)) == nil)
            m.petted(now: Date().addingTimeInterval(5))
            check("a stroke soon after is told to the session as being about the new scene, and decides nothing by itself", (of("event").last?["facts"] as? String)?.contains("right after your scene \"guitar\", which you made up just now") == true && m.book.named("guitar")?.state == .kept && of("lessons").isEmpty)
            m.receive(["type": "stage", "silent": true, "turn": m.turn]); m.receive(["type": "done", "ok": true, "turn": m.turn])
            m.receive(["type": "lessons", "id": 1, "character": "octopus", "text": "1. Props stay small."]); m.receive(["type": "lessons", "id": 2, "character": "alpaca", "text": "not mine"])
            check("its lessons are kept in its own sketchbook", m.book.lessons == "1. Props stay small.")
            new("do a cartwheel", "does a cartwheel")
            check("the next request carries its lessons and a kept scene to go by", of("write_scene").last?["lessons"] as? String == "1. Props stay small." && of("write_scene").last?["examples"] as? [String] == ["scene = { }"])
            answer(["script": "scene = { 2 }", "film": film("cartwheel")])
            m.shaken(now: Date().addingTimeInterval(5))
            check("a shake soon after takes nothing out by itself", m.book.named("cartwheel") != nil && m.shakeUntil > Date())
            m.shakeUntil = .distantPast  // End the simulated pause before unrelated scenarios.
            m.receive(["type": "stage", "silent": true, "turn": m.turn]); m.receive(["type": "done", "ok": true, "turn": m.turn])
            m.busy = true
            let removed = m.removeSceneTool(["name": "cartwheel", "reason": "the legs went through the floor"])
            check("the session takes it out with its reason, and the writer's notes are written again from the scenes taken out only", removed.0 && m.book.named("cartwheel") == nil && m.book.scenes.first { $0.name == "cartwheel" }?.reason == "the legs went through the floor"
                  && (of("lessons").last?["judged"] as? [[String: Any]])?.map { $0["verdict"] as? String } == ["rejected"])
            check("a scene it doesn't have can't be taken out", !m.removeSceneTool(["name": "nothing", "reason": ""]).0)
            m.busy = false
            Setup.artStyle = "No food.\n" + String(repeating: "a", count: 4000)
            check("the user's style notes are a file of their own, cut to size", Setup.artStyle.hasPrefix("No food.") && Setup.artStyle.count == Setup.longestArtStyle && FileManager.default.fileExists(atPath: Setup.artStyleFile.path))
            giveTestPastimes()
            let writes = of("write_scene").count
            stage("juggle", ["scene": "Juggling"])
            check("a stage line naming one of its own pastimes shows it, and asks no writer", m.askedMood?.mood == .pastime && m.askedMood?.name == "juggling" && m.pastimeNow == "juggling" && m.performance == nil && of("write_scene").count == writes)
            m.askedMood = nil
            stage("play your guitar", ["scene": "guitar"])
            let again2 = of("scene_film").last
            check("one naming a kept scene has its film made again from the kept script", again2?["script"] as? String == "scene = { }" && m.performance == nil && of("write_scene").count == writes)
            m.receive(["type": "film", "id": again2?["id"] as? Int ?? -1, "ok": true, "film": film("guitar")])
            check("and it plays when the film comes", m.performance?.name == "guitar" && m.sceneNow(at: Date().addingTimeInterval(1)) != nil)
            m.performance = nil
            // Ticking a model also advances its idle activities. Keep that clock local to the replay test.
            if let guitar = m.book.named("guitar") {
                let replay = Model()
                replay.testSend = { _ in }
                replay.reduceMotion = { false }
                let id = replay.play(guitar, asked: true, now: Date().addingTimeInterval(-8))
                replay.forUser = (-1, id)
                replay.listening = true
                replay.filmArrived(id: id, ok: true, film: film("guitar"))
                let deferred = replay.performance == nil && replay.sceneLater?.what.name == "guitar"
                replay.listening = false
                replay.tick(now: Date().addingTimeInterval(1))
                check("requested replay waits for listening to finish", deferred && replay.performance?.name == "guitar")
                replay.performance = nil
                let cancelled = replay.play(guitar, asked: true, now: Date())
                replay.stop()
                replay.filmArrived(id: cancelled, ok: true, film: film("guitar"))
                check("a stopped replay stays cancelled", replay.performance == nil && replay.sceneLater == nil)
            } else { check("replay fixture available", false) }
            stage("what time is it", ["scene": ""]); stage("hm", ["scene": "no such scene"])
            check("a stage line with no scene, or one it doesn't have, moves nothing and asks no writer", m.performance == nil && m.askedMood == nil && of("write_scene").count == writes)
            new("dance a jig", "dances a jig")
            m.sceneArrived(id: of("write_scene").last?["id"] as? Int ?? -1, ["script": "scene = { 4 }", "film": film("jig")], now: Date().addingTimeInterval(90))
            check("however long a scene it asked for took, it plays when it comes", m.performance?.name == "jig" && m.status(now: Date())["pending scenes"] == nil)
            check("a follow-up can identify the playing scene only during its performance",
                  m.status(now: m.performedSince)["playing scene"] == "jig" &&
                  m.status(now: m.performedSince.addingTimeInterval(60))["playing scene"] == nil)
            let when = m.performedSince
            m.recentScenes = [("jig", m.book.character, when), ("wave", m.book.character, when.addingTimeInterval(-2))]
            check("follow-ups distinguish recent actions from current playback and expire",
                  m.status(now: when.addingTimeInterval(60))["recent scenes"] == "newest first, jig, wave" &&
                  m.status(now: when.addingTimeInterval(120))["recent scenes"] == nil)
            m.requestPrivate = true
            let hiddenHistory = m.status(now: when)["recent scenes"]
            m.requestPrivate = false
            m.forgetContext()
            check("private and reset conversations omit action history", hiddenHistory == nil && m.status(now: when)["recent scenes"] == nil)
            // Only a scene the user asked to see is waited for, with its thinking scene.
            m.performance = nil; m.arrivedAt = .distantPast; m.dizzyUntil = .distantPast; m.pettedUntil = .distantPast; m.celebrateUntil = .distantPast
            stage("draw me a cat", ["scene": "new", "what": "draws a cat", "wait": true]); m.busy = false; m.speaking = false
            let waitedThinks = m.mood(at: Date()) == .thinking
            let waiting = m.drawingWaited; m.stop(); let stoppedCalm = m.mood(at: Date()) != .thinking; m.drawingWaited = waiting
            m.sceneArrived(id: of("write_scene").last?["id"] as? Int ?? -1, ["script": "scene = { 5 }", "film": film("cat")], now: Date())
            new("tell me about tea", "pours a cup of tea", wait: false); m.busy = false; m.speaking = false
            let ownThinks = m.mood(at: Date()) == .thinking
            m.performance = nil; m.lookDone = []
            m.sceneArrived(id: of("write_scene").last?["id"] as? Int ?? -1, ["script": "scene = { 6 }", "film": film("tea")], now: Date().addingTimeInterval(30))
            let ownKept = m.performance == nil && m.book.named("tea")?.state == .kept && m.lookDone.contains { $0.contains("kept as \"tea\"") && $0.contains("answer was over") }
            check("a new scene the user asked to see shows its thinking scene until it comes; one the reply chose by itself doesn't, and coming after the answer it is kept, not played",
                  waitedThinks && stoppedCalm && !ownThinks && ownKept)
            m.performance = nil; m.lookDone = []
            // Asked for a scene, then asked how it is going. The new request sets the scene aside.
            new("juggle fire", "juggles fire"); let fire = of("write_scene").last?["id"] as? Int ?? -1
            new("how is it going", ""); let statusSent = (of("user").last?["status"] as? [String: String])?["pending scenes"] ?? ""
            m.overheardNext = true
            check("an overheard turn gets no pending scene descriptions", m.status(now: Date())["pending scenes"] == nil)
            m.overheardNext = false
            m.sceneArrived(id: fire, ["none": true, "blocked": true, "why": "the picture is broken:\n the \"mascot\" is missing in \(NSHomeDirectory())/x"])
            let stoppedTold = m.lookDone.last ?? ""
            new("spin", "spins"); let spin = of("write_scene").last?["id"] as? Int ?? -1; new("and now?", "")
            m.sceneArrived(id: spin, ["script": "scene = { 5 }", "film": film("spin")])
            check("a scene it asked for is in the next request's status while drawn, and what became of it is told even after a newer request: why it wasn't drawn (one line, no home folder), or the name it is kept as",
                  statusSent.contains("juggles fire") && stoppedTold.contains("\"juggles fire\" asked at") && stoppedTold.contains("was not drawn: the critic stopped it (the picture is broken: the mascot is missing in ~/x)")
                  && m.lookDone.last?.contains("\"spins\" asked at") == true && m.lookDone.last?.contains("kept as \"spin\"") == true && m.performance == nil && m.drawingAsked.isEmpty)
            m.lookDone = []
            new("wobble", "wobbles"); let wobble = of("write_scene").last?["id"] as? Int ?? -1; m.transcribing = true
            m.sceneArrived(id: wobble, ["none": true, "why": "the script failed"]); m.transcribing = false
            check("one that failed is told also when it comes while the user is talking", m.lookDone.last?.contains("\"wobbles\" asked at") == true && m.lookDone.last?.contains("was not drawn (the script failed)") == true)
            m.lookDone = []
            let costLog = UsageLog(file: FileManager.default.temporaryDirectory.appending(path: "ca-cost-\(UUID().uuidString).jsonl")); m.usageLog = costLog
            let costArgued = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
            UserDefaults.standard.setVolatileDomain(costArgued.merging(["debug": true]) { _, new in new }, forName: UserDefaults.argumentDomain)
            new("hop", "hops"); let hop = of("write_scene").last?["id"] as? Int ?? -1
            m.sceneArrived(id: hop, ["none": true, "blocked": true, "why": "too few frames"])
            check("a scene the critic stopped is logged with its reason", costLog.entries().contains { $0["event"] as? String == "performance" && $0["kind"] as? String == "blocked" && $0["why"] as? String == "too few frames" })
            m.lookDone = []
            new("do a backflip", "does a backflip")
            let flip = of("write_scene").last?["id"] as? Int ?? -1
            m.dropPerformance()      // another request came, or a game began, while it was being written
            m.sceneArrived(id: flip, ["script": "scene = { 6 }", "film": film("backflip"), "tokens": 3000, "criticTokens": 600])
            check("a scene dropped while it was written is not played, but is kept for another time", m.performance == nil && m.book.named("backflip")?.state == .kept && m.setAside.isEmpty)
            new("blow up a balloon", "blows up a balloon")
            m.listening = true
            answer(["script": "scene = { 5 }", "film": film("balloon"), "tokens": 2500, "looked": 900, "criticTokens": 400])
            let held = m.performance == nil && m.sceneLater?.what.name == "balloon" && m.book.named("balloon")?.shown == 0
            UserDefaults.standard.setVolatileDomain(costArgued, forName: UserDefaults.argumentDomain)
            let costs = costLog.entries().filter { $0["event"] as? String == "performance" }
            check("what writing a scene and checking it spent is logged beside their times, also for one set aside",
                  costs.contains { $0["kind"] as? String == "kept for later" && $0["tokens"] as? Int == 3600 } && costs.contains { $0["kind"] == nil && $0["tokens"] as? Int == 2500 && $0["ms"] != nil }
                  && costs.contains { $0["kind"] as? String == "checked" && $0["ms"] as? Int == 900 && $0["tokens"] as? Int == 400 })
            try? FileManager.default.removeItem(at: costLog.file)
            m.tick(now: Date().addingTimeInterval(1))
            let stillHeld = m.performance == nil
            m.listening = false
            m.tick(now: Date().addingTimeInterval(2))
            check("a new scene that comes while it is listening is played as soon as it stops", held && stillHeld && m.performance?.name == "balloon" && m.sceneLater == nil && m.book.named("balloon")?.shown == 1)
            m.performance = nil
            new("spin a plate", "spins a plate")
            m.listening = true; answer(["script": "scene = { 6 }", "film": film("plate")]); m.listening = false
            m.tick(now: Date().addingTimeInterval(Stage.waitsFor + 5))
            check("but not if that is much later: then it waits in the sketchbook", m.performance == nil && m.sceneLater == nil && m.book.named("plate") != nil)
            new("sing", "sings"); answer(["none": true])
            check("nothing to show is nothing", m.performance == nil && m.askedMood == nil)
            // A character made as scripts.
            m.receive(["type": "characters", "list": CharacterPack.listedCharacters() + [["id": "sprig", "own": false, "title": "Sprig {x}", "about": "A little green grass snake.", "scenes": ["idle", "listening", "running", "tea"], "said": [["name": "tea", "about": "drinks tea", "when": "", "seconds": 8], ["name": "idle", "about": "stands", "when": "", "seconds": 8]], "worn": ["hat"]], ["id": "octopus", "name": "Fake", "scenes": []], ["id": "../x", "name": "Bad", "scenes": []]]])
            let sprig = CharacterPack.named("sprig")
            check("the user's own script characters are offered, and none can stand in for one that ships", sprig?.name == "Sprig x" && sprig?.scripted?.contains("tea") == true && CharacterPack.all.filter { $0.id == "octopus" }.count == 1 && CharacterPack.named("octopus")?.scripted == nil && CharacterPack.all.count == shippedListed().count + 1 && CharacterPack.all.filter { $0.scripted != nil }.map(\.id) == ["sprig"])
            UserDefaults.standard.setVolatileDomain(prefs.merging(["character": "sprig"]) { $1 }, forName: UserDefaults.argumentDomain)
            m.performance = nil; m.askedMood = nil; sent = []
            let t0 = Date()
            let blank = m.filmShapes(for: .listening, at: t0)
            check("chosen, it is drawn from its own scripts, and shows nothing of another creature while a film is on its way", blank.isEmpty
                  && of("film").contains { $0["character"] as? String == "sprig" && $0["scene"] as? String == "listening" } && of("film").contains { $0["scene"] as? String == "idle" })
            for f in of("film") { m.receive(["type": "film", "id": f["id"] as? Int ?? -1, "ok": true, "film": film(f["scene"] as? String ?? "")]) }
            check("its films are its own", !m.filmShapes(for: .listening, at: t0).isEmpty && m.films.keys.allSatisfy { $0.hasPrefix("sprig/") || $0.hasPrefix("octopus/") })
            sent = []; _ = m.filmShapes(for: .thinking, at: t0)
            check("a scene it wasn't given: it stands by", !m.filmShapes(for: .thinking, at: t0).isEmpty && !of("film").contains { $0["scene"] as? String == "thinking" })
            check("it does only the pastimes it has, and wears only what it has a script for", CharacterPack.chosen.pastime("tea") != nil && CharacterPack.chosen.pastime("juggling") == nil && CharacterPack.chosen.pastime("idle") == nil && m.playable.map(\.name) == ["idle", "tea"] && sprig?.wornScripts == ["hat"])
            _ = m.filmShapes(for: .running, at: t0, dir: -1)
            check("a game tells it which way it runs", of("film").contains { ($0["given"] as? [String: Any])?["dir"] as? Int == -1 })
            sent = []; m.walkDir = 1; _ = m.filmShapes(for: .running, at: t0)
            let traveler = Model()
            var directions: [Int] = []
            traveler.testSend = { if let given = $0["given"] as? [String: Any], let dir = given["dir"] as? Int { directions.append(dir) } }
            traveler.walkDir = 1
            traveler.listening = true
            traveler.errandMood = .running
            traveler.travelDir = -1
            check("listening during a trip keeps the running feet", traveler.mood(at: t0) == .running)
            _ = traveler.filmShapes(for: .running, at: t0)
            traveler.travelDir = 1
            _ = traveler.filmShapes(for: .running, at: t0)
            traveler.travelDir = nil
            check("listening resumes at the destination", traveler.mood(at: t0) == .listening)
            check("a carry can look left then right while the sticker stays on one side", directions == [-1, 1] && traveler.walkDir == 1)
            check("a walk runs the way it goes too, never with no way to look", of("film").contains { ($0["given"] as? [String: Any])?["dir"] as? Int == 1 })
            UserDefaults.standard.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
            // exit() skips defer. Only this test's UUID folder belongs to the run.
            try? FileManager.default.removeItem(at: folder)
            print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }

    static func nonverbalReply(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-nonverbal" else { return }
        UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "performances": true], forName: UserDefaults.argumentDomain)
        giveTestPastimes()
        var wrong = 0, sent: [String] = []
        func check(_ label: String, _ condition: Bool) {
            print(condition ? "PASS" : "FAIL", label)
            if !condition { wrong += 1 }
        }
        let m = Model()
        m.testSend = { sent.append($0["type"] as? String ?? "") }
        m.reduceMotion = { false }; m.arrivedAt = .distantPast
        @MainActor func ask(_ scene: String, _ face: String = "", end: Bool = false) {
            m.input = "Show me"; m.submit()
            m.receive(["type": "stage", "scene": scene, "face": face, "nonverbal": "Гаразд.", "end": end, "turn": m.turn])
        }
        @MainActor func done() { m.receive(["type": "done", "turn": m.turn, "ok": true]) }
        ask("juggling", "wink smile")
        let first = m.turn
        check("the gesture and face start together without waiting for done",
              m.askedMood?.name == "juggling" && m.cuedGesture == m.askedMood?.began && m.expression?.face.eyes == .wink && m.activity.isEmpty)
        done()
        check("a visual answer counts as answered without opening speech", !m.silentReply && !m.speaking && m.text.isEmpty &&
              m.speaker.heldWords.isEmpty && m.lastAnswered != nil && m.askedMood != nil)
        m.clicked()
        check("click dismisses a visual reply", m.askedMood == nil && m.expression == nil)
        ask("", "happy heart", end: true)
        check("a face alone can close the conversation", m.endsConversation && m.mood == .idle && m.expression?.face.sign == .heart)
        done()
        ask("tea")
        m.receive(["type": "stage", "nonverbal": "Old", "face": "sad", "turn": first])
        check("new turns replace the expression and reject late gestures", m.askedMood?.name == "tea" && m.expression == nil)
        m.stop(now: true)
        check("Stop clears only the active visual response", m.askedMood == nil && m.nonverbal == nil)
        m.reduceMotion = { true }
        ask("juggling"); done()
        check("Reduce Motion gives a silent text alternative", m.text == "Гаразд." && !m.speaking && m.askedMood == nil)
        m.reduceMotion = { false }
        ask("new"); done()
        check("unknown scenes use text without starting a writer", m.text == "Гаразд." && !sent.contains("write_scene") && !sent.contains("scene_film"))
        ask("", "unknown"); done()
        check("an unusable face is never an empty answer", m.text == "Гаразд.")
        m.input = "Someone else"; m.submit()
        m.receive(["type": "stage", "silent": true, "nonverbal": "Yes", "face": "wink"]); done()
        check("unaddressed speech stays silent", m.silentReply && m.text.isEmpty && m.nonverbal == nil)
        exit(wrong == 0 ? 0 : 1)
    }

    static func performance(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-performance" {
            Task { @MainActor in
                var prefs: [String: Any] = ["speak": false, "wake": false, "language": "en", "followUp": 60.0, "screenshotOffers": false, "selectedText": false, "dueAlerts": false, "whisper": false, "instant": true, "performances": true, "seasonalHat": false, "weatherLooks": false]
                UserDefaults.standard.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                var sent: [[String: Any]] = []
                let m = Model(); m.testSend = { sent.append($0) }
                @MainActor func of(_ type: String) -> [[String: Any]] { sent.filter { $0["type"] as? String == type } }
                @MainActor func asks() -> [[String: Any]] { of("write_scene") }
                @MainActor func stage(_ said: String, _ line: [String: Any]) { m.input = said; m.submit(); m.receive(["type": "stage"].merging(line) { $1 }) }
                @MainActor func done() { m.receive(["type": "done", "ok": true, "stopped": false, "error": ""]) }
                @MainActor func rested() { m.performance = nil; m.askedMood = nil; m.sceneLater = nil }
                func film(_ name: String, seconds: Double = 4) -> [String: Any] { ["name": name, "about": "does \(name)", "when": "any", "fps": 15, "seconds": seconds, "frames": (0..<Int(seconds * 15)).map { i in [["r", Double(i), 0, 1, 1, "#ffffff", 1]] }] }
                @MainActor func arrive(_ name: String) { m.receive(["type": "scene", "id": asks().last?["id"] as? Int ?? -1, "script": "scene = { }", "film": film(name)]) }
                @MainActor func later(_ s: Double) -> Date { Date().addingTimeInterval(s) }
                do {
                    giveTestPastimes()
                    defer { CharacterPack.setScripted(shippedListed()) }
                    let cued = Model()
                    cued.testSend = { _ in }
                    cued.reduceMotion = { false }
                    cued.input = "Two phrases"
                    cued.submit()
                    cued.speaker.muted = false
                    cued.receive(["type": "stage", "scene": "", "face": "wide"])
                    cued.receive(["type": "part"])
                    cued.receive(["type": "delta", "text": "Then "])
                    cued.receive(["type": "stage", "cue": true, "face": "wink", "scene": "juggling"])
                    let queued = cued.partCues[0]?.first
                    check("a cue waits at the right place in the next spoken part", queued?.offset == 5 && cued.expression?.face.eyes == .wide)
                    queued?.action()
                    check("a cue can combine a gesture and face", cued.expression?.face.eyes == .wink && cued.askedMood?.name == "juggling")
                    cued.turn += 1
                    cued.expression = nil
                    queued?.action()
                    check("a later turn discards old cues", cued.expression == nil)
                }
                do {    // a reply's quick expression: the conversation chooses it, sad news included
                    let f = Model(); f.testSend = { _ in }
                    f.input = "thanks, that was great"; f.submit(); f.receive(["type": "stage", "scene": "", "face": "happy smile heart"])
                    let shown = f.expression(at: Date())
                    let gone = f.expression(at: Date().addingTimeInterval(Expression.unsaid + 0.5)) == nil
                    f.busy = false; f.expression = nil
                    f.input = "my grandmother died yesterday"; f.submit(); f.receive(["type": "stage", "scene": "", "face": ""])
                    check("expression: a stage line's face shows at once and goes a few seconds later; none given, none shown", shown?.eyes == .happy && shown?.sign == .heart && gone && f.expression == nil)
                }

                stage("could you leap over your own head?", ["scene": "new", "what": "leap high and flip over its own head"])
                check("a new scene goes to the scene writer with only what to show", asks().count == 1 && asks()[0]["wanted"] as? String == "leap high and flip over its own head" && asks()[0]["invent"] == nil && asks()[0]["known"] == nil && of("user").first?["body"] as? Bool == true && of("write_ready").isEmpty)
                m.receive(["type": "delta", "text": "Here I go, "]); m.receive(["type": "paragraph"]); m.receive(["type": "delta", "text": "leaping."])
                check("its words don't wait for the scene", m.text == "Here I go, \n\nleaping." && m.performance == nil)
                m.receive(["type": "paragraph"]); m.receive(["type": "delta", "text": "Let me look where it is."]); let heldBefore = m.speaker.heldWords
                m.receive(["type": "tool", "name": "mcp__mac__look_at_screen"])
                check("words before a tool are said when the tool starts, not kept for the words after it", heldBefore == "Let me look where it is." && m.speaker.heldWords.isEmpty)
                arrive("flip")
                check("and it plays what comes back, for as long as it lasts", m.performance?.name == "flip" && m.mood(at: later(1)) == .performing && m.sceneNow(at: later(1)) != nil && m.sceneNow(at: later(5)) == nil)
                m.petted(now: later(5)); check("stroked soon after, it stays, as every scene it makes does", m.book.kept.map(\.name) == ["flip"])
                done(); sent = []

                giveTestPastimes()
                rested(); stage("jump out of a plane into a volcano", ["scene": ""])
                check("no scene: nothing is asked or shown", asks().isEmpty && m.performance == nil && m.askedMood == nil); done()
                rested(); sent = []; stage("all went well", ["scene": "juggling"])
                check("one of the character's own scenes plays at once, with no writer", asks().isEmpty && m.pastimeNow == "juggling"); done()
                rested(); sent = []; stage("and again", ["scene": "juggling"])
                check("and again right after: the conversation decides how often, not a timer", m.pastimeNow == "juggling"); done()
                rested(); sent = []; m.receive(["type": "tool", "name": "mcp__mac__calendar_events", "detail": ""]); stage("great news", ["scene": "juggling"])
                check("a named scene plays in a conversation with something private in it too", m.pastimeNow == "juggling"); done()
                m.newChat(); rested(); sent = []; m.startFocus(minutes: 10); stage("good progress", ["scene": "juggling"]); stage("good progress", ["scene": "new", "what": "a cheer"])
                check("nothing during focus: a border, not a choice", asks().isEmpty && m.askedMood == nil); done(); m.endFocus()
                // In a call: a scene in a reply to the user's own request plays, new, kept or the
                // character's own; one the conversation chooses in a turn of its own (an event) keeps still, as before.
                m.inCallNow = true
                rested(); sent = []; stage("jump on one leg", ["scene": "new", "what": "hops on one leg"]); arrive("one-leg hop")
                let newInCall = m.performance?.name == "one-leg hop"; done()
                rested(); sent = []; stage("the flip again", ["scene": "flip"])
                m.receive(["type": "film", "id": of("scene_film").last?["id"] as? Int ?? -1, "ok": true, "film": film("flip")]); let keptInCall = m.performance?.name == "flip"; done()
                rested(); sent = []; stage("juggle", ["scene": "juggling"]); let ownInCall = m.pastimeNow == "juggling"; done()
                rested(); sent = []; m.busy = true; m.turn += 1; m.eventTurn = m.turn; m.take(stage: ["scene": "juggling"]); m.take(stage: ["scene": "new", "what": "a wave"])
                let eventInCall = m.pastimeNow == nil && asks().isEmpty; m.eventTurn = nil; m.busy = false
                rested(); sent = []; stage("hop", ["scene": "new", "what": "hop"]); m.listening = true; arrive("call hop"); m.listening = false; m.tick(); let waited = m.performance?.name == "call hop"; done()
                rested(); sent = []; m.overheardNext = true; stage("and then we jump, he said", ["scene": "new", "what": "a jump"]); let overheard = asks().isEmpty; done(); m.overheardTurn = false
                // A kept scene of its own still on its way when the user's reply plays one of the character's own: not let through.
                rested(); sent = []; let unasked = m.play(m.book.named("flip")!, asked: false, now: Date()); stage("juggle", ["scene": "juggling"])
                m.receive(["type": "film", "id": unasked, "ok": true, "film": film("flip")]); let notCarried = m.performance?.name != "flip"; done()
                m.inCallNow = false
                check("in a call a scene the user asked for plays (new, kept, its own; also after it stopped listening); one in a turn of its own, words overheard, or an unasked film on its way keep still",
                      newInCall && keptInCall && ownInCall && eventInCall && waited && overheard && notCarried)

                rested(); sent = []; stage("one", ["scene": "new", "what": "hop"]); let old = asks()[0]["id"] as? Int ?? -1; done(); m.input = "two"; m.submit()
                m.receive(["type": "scene", "id": old, "script": "scene = { }", "film": film("stale hop")]); check("a scene for an earlier request is not played, but is kept for another time", m.performance == nil && m.book.named("stale hop") != nil); done()
                rested(); sent = []; stage("hop", ["scene": "new", "what": "hop"]); m.sceneArrived(id: asks()[0]["id"] as? Int ?? -1, ["script": "scene = { }", "film": film("late hop")], now: later(90))
                check("one that comes late still plays, and is in the sketchbook", m.performance?.name == "late hop" && m.book.named("late hop") != nil); m.performance = nil; done()
                rested(); sent = []; stage("hop", ["scene": "new", "what": "hop"]); m.receive(["type": "permission", "id": 9, "tool": "Bash", "detail": "ls"]); arrive("card hop")
                check("never over an approval", m.performance == nil); m.approvals = []; done()

                // Silent: the words were not meant for it.
                m.newChat(); rested(); sent = []; m.lastAnswered = nil; m.input = "honey, have you seen my keys"; m.submit()
                m.receive(["type": "stage", "silent": true]); m.receive(["type": "delta", "text": "No idea!"]); done()
                check("silent: nothing is shown or said, and it is no answer to judge", m.text.isEmpty && m.activity.isEmpty && m.lastAnswered == nil && !m.busy)
                do {    // the television can't hold it awake; an unspoken ending stays a moment to be read
                    let w = Model(); w.testSend = { _ in }; let t0 = Date()
                    w.summon(now: t0); w.accept("what time is it", now: t0); w.receive(["type": "done", "ok": true, "stopped": false, "error": ""])
                    let window = w.awakeUntil
                    w.accept("and in other news the bank held rates", now: t0.addingTimeInterval(20)); w.receive(["type": "stage", "silent": true]); w.receive(["type": "done", "ok": true, "stopped": false, "error": ""])
                    check("silent: attending ends when it would have before those words", w.awakeUntil <= window && w.awake)
                    w.sleep(); w.summon(now: t0); w.quiet = true; w.input = "thanks, that's all"; w.submit()
                    w.receive(["type": "stage", "scene": "", "end": true]); w.receive(["type": "delta", "text": "Any time."]); w.receive(["type": "done", "ok": true, "stopped": false, "error": ""])
                    let now = Date(); w.tick(now: now.addingTimeInterval(1)); let readable = w.awake && w.text == "Any time."; w.tick(now: now.addingTimeInterval(Model.readingTime + 2))
                    check("end: a reply that wasn't spoken stays a moment to be read, then attending ends", readable && !w.awake)
                }
                // The end of the conversation, judged by the conversation.
                m.summon(); let t = Date()
                m.input = "thanks, that's all"; m.submit(); m.receive(["type": "stage", "scene": "", "end": true]); m.receive(["type": "delta", "text": "Any time."])
                let stillAwake = m.awake; done(); m.tick(now: t.addingTimeInterval(1))
                check("end: attending ends once the reply has been said, not before", stillAwake && !m.awake)
                var delivered: [String] = []
                m.summon(); m.testDeliver = { delivered.append($0) }; m.take("stop", now: Date()); m.tick(now: Date().addingTimeInterval(2)); m.testDeliver = nil
                check("\"stop\" by itself ends attending at once, as Esc would, and goes to no one", !m.awake && delivered.isEmpty)
                sent = []; m.summon(); m.accept("what time is it", now: Date()); done(); m.accept("honey, the keys are on the table", now: Date()); done()
                check("a request after being called is told as such; one heard while still listening is marked overheard", of("user").map { $0["overheard"] as? Bool } == [false, true])
                m.sleep()
                check("only the word by itself is a stop", WakePhrase.isStop("Stop!") && WakePhrase.isStop("стоп") && WakePhrase.isStop("\(Persona.name), stop") && !WakePhrase.isStop("stop the music") && !WakePhrase.isStop("стоп фокус") && !WakePhrase.isStop("thank you") && !WakePhrase.isStop("bye"))

                do {    // Fn while it works: the request ends at once and it listens while the key is down; late words of the stopped one are dropped
                    var out: [[String: Any]] = []
                    let w = Model(); w.testSend = { out.append($0) }; let t0 = Date()
                    w.summon(now: t0); w.accept("what is the weather", now: t0)
                    w.receive(["type": "tool", "name": "mcp__mac__calendar_events", "activity": "reading", "detail": "", "turn": w.turn]); let thinks = w.mood(at: t0) == .thinking
                    w.receive(["type": "permission", "id": 41, "tool": "Bash", "detail": "ls"]); let card = w.mood(at: t0) == .asking; w.approvals = []
                    check("while it works it shows its thinking scene, whatever tool it uses; a card waiting for the user shows instead", thinks && card)
                    let old = w.turn
                    w.holdToTalk(true, now: t0.addingTimeInterval(1)); try? await Task.sleep(for: .milliseconds(100))
                    let stopped = out.contains { $0["type"] as? String == "stop" && $0["turn"] as? Int == old }
                    check("Fn while it works ends the request at once and listens while the key is down", !w.busy && stopped && w.holding && w.awake && w.awakeUntil == .distantFuture && w.mood(at: Date()) != .thinking)
                    let before = w.text; w.receive(["type": "delta", "text": "late words", "turn": old])
                    check("late words of the stopped request are dropped", w.text == before && !w.busy)
                    w.holdCancelled()
                }

                let moment = later(20)
                @MainActor func show(_ name: String, at when: Date) { if let s = m.book.named(name), let f = Film(film(name)) { m.perform(Performance(name: s.name, about: s.about, when: s.when, scene: .init(script: s.script, film: f)), now: when, reactable: true) } }
                m.book.add(name: "wobble", about: "wobbles", when: ["any"], script: "scene = { 1 }")
                show("wobble", at: moment); m.shaken(now: moment.addingTimeInterval(1)); check("shaken, it is dizzy, and the scene stays until the session says", m.book.named("wobble") != nil && m.mood(at: moment.addingTimeInterval(1.5)) == .dizzy)
                m.shakeUntil = .distantPast  // End the simulated pause before unrelated scenarios.
                m.book.add(name: "nod", about: "nods", when: ["any"], script: "scene = { 2 }")

                let log = "# Changelog\n\n## Unreleased\n\n- not yet\n\n## 0.10.0 — x\n\n- ten\n\n## 0.9.1 — x\n\n- fix\n\n## 0.9.0 — x\n\n- nine\n"
                do {
                    let update = Model(), d = UserDefaults.standard
                    let prior = d.object(forKey: "lastVersion")
                    defer { d.set(prior, forKey: "lastVersion") }
                    var messages: [[String: Any]] = []
                    update.engine = "cloud"; update.online = true; update.testSend = { messages.append($0) }
                    d.set("0.9.0", forKey: "lastVersion")
                    update.loadUpdateContext(changelog: log, version: "0.10.0")
                    let quiet = messages.isEmpty && update.heldUnasked.isEmpty && update.text.isEmpty
                    for question in ["How are you?", "Що нового?"] {
                        update.input = question; update.submit(); update.finish()
                    }
                    let turns = messages.filter { $0["type"] as? String == "user" }
                    check("upgrade facts travel in ordinary status across turns without making Buddy speak",
                          quiet && turns.count == 2 && turns.allSatisfy {
                              ($0["status"] as? [String: String])?["buddy update"] == "Buddy updated from 0.9.0 to 0.10.0. ten fix"
                          })
                    update.loadUpdateContext(changelog: log, version: "0.10.0")
                    let unchanged = update.releaseContext == nil
                    d.removeObject(forKey: "lastVersion")
                    update.loadUpdateContext(changelog: log, version: "0.10.0")
                    check("a restart or first install is not an upgrade", unchanged && update.releaseContext == nil)
                }
                check("versions compare as numbers, and what's new is read from the changelog", AppVersion.isNewer("0.10.0", than: "0.9.3") && !AppVersion.isNewer("0.9.0", than: "0.9.0") && AppVersion.isNewer("1.0", than: "0.99.9")
                      && AppVersion.news(log, after: "0.9.0", upTo: "0.10.0") == ["ten", "fix"] && AppVersion.news(log, after: "0.10.0", upTo: "0.10.0").isEmpty)
                giveTestPastimes()
                check("everything it can play by name is listed, with what it shows", m.playable.contains { $0.name == "snowman" && $0.about == "builds a snowman" } && m.playable.contains { $0.name == "thinking" }
                      && m.playable.count == 12 && !m.playable.contains { $0.name == "broken" || $0.name.contains("x") })

                // Kept scenes: the app's moments that use them.
                m.book.add(name: "ski run", about: "skis downhill, poles out", when: ["winter"], script: "scene = { 3 }")
                check("a moment can use a kept scene, one per moment", m.book.use("ski run", for: "goodbye", on: true) && m.book.forEvent("goodbye")?.name == "ski run" && !m.book.use("ski run", for: "lunch", on: true)
                      && m.book.use("flip", for: "goodbye", on: true) && m.book.forEvent("goodbye")?.name == "flip" && m.book.use("ski run", for: "goodbye", on: true))
                m.busy = true
                check("a scene in use can't be taken out, nor forgotten", !m.removeSceneTool(["name": "ski run", "reason": ""]).0 && m.book.named("ski run")?.uses == ["goodbye"] && !m.book.remove("ski run"))
                m.busy = false
                m.newChat(); rested(); sent = []; stage("thanks, bye", ["scene": "", "end": true])
                check("ending with no scene named, the goodbye it was given is played, without asking the writer", asks().isEmpty && of("scene_film").last?["script"] as? String == "scene = { 3 }")
                m.receive(["type": "film", "id": of("scene_film").last?["id"] as? Int ?? -1, "ok": true, "film": film("ski run")])
                check("and shows when its film comes", m.performance?.name == "ski run"); done()
                m.inCallNow = true; rested(); sent = []; stage("thanks, bye", ["scene": "", "end": true])
                m.receive(["type": "film", "id": of("scene_film").last?["id"] as? Int ?? -1, "ok": true, "film": film("ski run")])
                check("in a call too: the goodbye ends the user's own conversation", m.performance?.name == "ski run"); done(); m.inCallNow = false
                _ = m.book.use("ski run", for: "goodbye", on: false); _ = m.book.use("ski run", for: "celebration", on: true)
                m.newChat(); rested(); sent = []; stage("the report is done", ["scene": "celebrating"])
                check("a reply that chooses to celebrate plays the scene the user gave to celebrations", asks().isEmpty && of("scene_film").last?["script"] as? String == "scene = { 3 }")
                m.receive(["type": "film", "id": of("scene_film").last?["id"] as? Int ?? -1, "ok": true, "film": film("ski run")]); done()
                _ = m.book.use("ski run", for: "celebration", on: false); _ = m.book.use("ski run", for: "goodbye", on: true)
                let listed = m.repertoireTool("repertoire_list", [:]).1
                check("the assistant can list what it does and give a kept scene to a moment", listed.contains("- juggling: juggles three balls") && listed.contains("- ski run: skis downhill, poles out; fits winter; used for goodbye")
                      && m.repertoireTool("repertoire_change", ["name": "flip", "action": "use", "moment": "timer"]).0 && m.book.forEvent("timer")?.name == "flip"  
                      && !m.repertoireTool("repertoire_change", ["name": "flip", "action": "forget"]).0 && m.repertoireTool("repertoire_change", ["name": "flip", "action": "unuse", "moment": "timer"]).0 && m.repertoireTool("repertoire_change", ["name": "flip", "action": "forget"]).0 && m.book.named("flip") == nil)
                _ = m.book.use("ski run", for: "goodbye", on: false); rested()
                m.busy = true; _ = m.removeSceneTool(["name": "ski run", "reason": ""]); m.busy = false
                check("free again, it can be taken out", m.book.named("ski run") == nil && m.book.scenes.contains { $0.name == "ski run" && $0.state == .rejected })
                rested(); m.perform(Performance(name: "juggling", mood: .pastime, seconds: 7), now: moment.addingTimeInterval(90))
                check("one of its own pastimes is shown when asked for", m.mood(at: moment.addingTimeInterval(91)) == .pastime && m.pastimeNow == "juggling" && m.mood(at: moment.addingTimeInterval(91 + 8)) != .pastime)
                m.shaken(now: moment.addingTimeInterval(92)); check("and shaking it does nothing to it", m.playable.contains { $0.name == "juggling" })
                m.shakeUntil = .distantPast  // End the simulated pause before unrelated scenarios.
                let before = Sketch(name: "old", about: "", when: ["any"], script: "scene = { }"), stored = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(before)) as? [String: Any]
                var older = stored ?? [:]; older["uses"] = nil; older["reason"] = nil
                let again = (try? JSONSerialization.data(withJSONObject: older)).flatMap { try? JSONDecoder().decode(Sketch.self, from: $0) }
                check("a sketchbook written before a field existed still reads", again?.name == "old" && again?.uses.isEmpty == true && again?.state == .kept)

                prefs["performances"] = false; UserDefaults.standard.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
                rested(); sent = []; stage("jump", ["scene": "new", "what": "jump"])
                check("switched off, it never acts, and the assistant is told", asks().isEmpty && of("user").first?["body"] as? Bool == false); done()
                prefs["performances"] = true; UserDefaults.standard.setVolatileDomain(prefs, forName: UserDefaults.argumentDomain)
                m.engine = "local"; rested(); sent = []; stage("jump", ["scene": "new", "what": "jump"]); check("nor on the local engine", asks().isEmpty); done()
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-moods": which animation shows for which activity.
    static func moods(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-moods" {
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                let m = Model(); m.testSend = { _ in }
                let later = m.startedAt.addingTimeInterval(5)
                check("it arrives, then waits", m.mood(at: m.startedAt.addingTimeInterval(0.3)) == .appearing && m.mood(at: later) == .idle)
                try? await Task.sleep(for: .seconds(Model.arrivalTime + 0.1))
                m.input = "tidy the notes"; m.submit()
                check("thinking before any tool", m.mood == .thinking)
                m.receive(["type": "tool", "name": "Grep", "activity": "searching", "detail": "x"])
                check("a tool doesn't change it: it keeps thinking", m.mood == .thinking)
                m.receive(["type": "delta", "text": "Found it."])
                m.receive(["type": "tool", "name": "mcp__mac__show_card", "activity": "none", "detail": ""])
                check("nor does showing a card", m.mood == .thinking)
                m.receive(["type": "permission", "id": 1, "tool": "Bash", "detail": "ls", "sessionRule": ""])
                check("an approval comes before everything", m.mood == .asking)
                m.approvals = []
                m.turnStarted = Date().addingTimeInterval(-30)      // a long job with tools
                m.receive(["type": "done", "ok": true, "stopped": false, "error": ""])
                check("a long job with tools ends without a party the reply did not choose", m.mood(at: Date().addingTimeInterval(1)) != .celebrating)
                giveTestPastimes()
                // Ten idle minutes on a simulated clock: what it plays, from when to when (seconds from its start).
                @MainActor func idle(_ m: Model, from: Double, minutes: Double) -> [(String, Double, Double)] {
                    var seen: [(String, Double, Double)] = [], was: String?, began = 0.0
                    defer { m.driftLasts = [:] }
                    for tenth in 0...Int(minutes * 600) {
                        let at = from + Double(tenth) / 10, now = m.startedAt.addingTimeInterval(at)
                        m.driftLasts = Dictionary(uniqueKeysWithValues: (m.drift ?? []).map { ($0, 0.01) })      // its look gave each a moment: one round each
                        m.passTime(now: now)
                        let playing = m.mood(at: now) == .pastime ? m.pastime?.name : nil
                        if playing != was { if let was { seen.append((was, began, at)) }; was = playing; began = at }
                    }
                    return seen
                }
                let n = Model(); n.testSend = { _ in }; n.reduceMotion = { false }
                let driftLog = UsageLog(file: FileManager.default.temporaryDirectory.appending(path: "ca-drift-\(UUID().uuidString).jsonl"))
                n.usageLog = driftLog
                let argued = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
                UserDefaults.standard.setVolatileDomain(argued.merging(["debug": true]) { _, new in new }, forName: UserDefaults.argumentDomain)
                let t0 = n.startedAt
                n.drift = ["kite", "coffee"]; n.driftRest = 60
                let seen = idle(n, from: 0, minutes: 10)
                check("the scenes its look chose, each for its length, with the rest it chose between them", seen.count >= 8 && seen.allSatisfy { (4.9...10.2).contains($0.2 - $0.1) } && Set(seen.map(\.0)) == ["kite", "coffee"]
                      && (59...62).contains(seen[0].1) && zip(seen, seen.dropFirst()).allSatisfy { (59.8...60.4).contains($1.1 - $0.2) })
                check("never the same one twice in a row", zip(seen, seen.dropFirst()).allSatisfy { $0.0 != $1.0 })
                UserDefaults.standard.setVolatileDomain(argued, forName: UserDefaults.argumentDomain)
                let driftLines = ((try? String(contentsOf: driftLog.settledFile, encoding: .utf8)) ?? "").split(separator: "\n").compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                let plays = driftLines.filter { $0["event"] as? String == "drift" && $0["kind"] as? String == "plays" }
                check("in debug, every scene it plays is logged by name with its rest", !seen.isEmpty && plays.count == seen.count
                      && plays.allSatisfy { ["kite", "coffee"].contains($0["scene"] as? String ?? "") && $0["rest"] as? Int == 60 })
                do {
                    UserDefaults.standard.setVolatileDomain(argued.merging(["debug": true]) { _, new in new }, forName: UserDefaults.argumentDomain)
                    defer { UserDefaults.standard.setVolatileDomain(argued, forName: UserDefaults.argumentDomain) }
                    let h = Model(); h.testSend = { _ in }; h.reduceMotion = { false }
                    let hLog = UsageLog(file: FileManager.default.temporaryDirectory.appending(path: "ca-drift-\(UUID().uuidString).jsonl")); h.usageLog = hLog
                    let start = h.arrivedAt.addingTimeInterval(Model.arrivalTime + 1)
                    h.passTime(now: start)                                                       // no look yet
                    h.drift = ["kite"]; h.driftRest = 0
                    h.typing = true
                    for s in 1...5 { h.passTime(now: start.addingTimeInterval(Double(s))) }      // held five times, logged once
                    h.typing = false; h.sharedHolds = true
                    for s in 6...8 { h.passTime(now: start.addingTimeInterval(Double(s) * 45)) }   // its writing and reading alternate; the cause is said, once
                    h.sharedHolds = false; h.passTime(now: start.addingTimeInterval(400))
                    let hl = ((try? String(contentsOf: hLog.settledFile, encoding: .utf8)) ?? "").split(separator: "\n").compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
                    let said = hl.filter { $0["event"] as? String == "drift" }.map { "\($0["kind"] ?? ""):\($0["why"] ?? $0["scene"] ?? "")" }
                    check("in debug, a hold is logged once with its cause (not the mood it brings), and so is its end and a rest", said == ["rests:no look chose scenes yet", "held:cloud open", "held:screen shared", "free:nothing holds it", "plays:kite"])
                    try? FileManager.default.removeItem(at: hLog.file)
                }
                do {    // Cut short by a passing thing, it goes on with what it was doing
                    let r = Model(); r.testSend = { _ in }; r.reduceMotion = { false }
                    let t = r.startedAt.addingTimeInterval(Model.arrivalTime + 1)
                    r.applyLook(["id": r.aroundId, "kinds": ["own"], "then": ["kite", "coffee", "juggling"], "lasts": ["kite": 2, "coffee": 2, "juggling": 2], "rest": 0], now: t)
                    r.passTime(now: t)
                    let first = r.pastime?.name ?? ""; var same = !first.isEmpty, at = t
                    for _ in 0..<6 {      // six desktops, one after another
                        at += 5; r.arrivedAt = at; r.passTime(now: at); same = same && r.pastime == nil
                        at += Model.arrivalTime + 0.1; r.passTime(now: at); same = same && r.pastime?.name == first
                    }
                    check("going on: after each walk to another desktop it carries on with the same scene", same)
                    let had = r.pastimeBefore
                    let told = r.boredom.history.summary(for: r.drift, now: at) ?? ""
                    check("going on: told to its looks as one start, not a stop", told.contains("latest starts: \(first)") && !told.contains("\(first), \(first)") && !told.contains("last stop"))
                    var end = at; while r.pastime?.name == first, r.pastimeNext == nil, end < at + 200 { end += 0.1; r.passTime(now: end) }
                    check("going on: for what is left of its length, not from the start", had >= 29 && end.timeIntervalSince(at) < 120 - had + 15)
                    var u = end; while (r.pastime == nil || r.pastimeNext != nil), u < end + 30 { u += 0.1; r.passTime(now: u) }
                    let stroked = r.pastime?.name ?? ""; r.petted(now: u + 1); u += 1 + Model.pettedTime + 0.1; r.passTime(now: u)
                    let afterStroke = r.pastime?.name == stroked && !stroked.isEmpty
                    r.eventTurn = nil; r.busy = false; r.arrivedAt = u + 0.5; r.passTime(now: u + 0.5); let walked = r.pastimePaused?.name == stroked
                    r.applyLook(["id": r.aroundId, "kinds": ["own"], "then": [String](), "rest": 0], now: u + 0.6)
                    let given = walked && r.pastimePaused == nil; r.applyLook(["id": r.aroundId, "kinds": ["own"], "then": ["kite", "coffee", "juggling"], "rest": 0], now: u + 0.7)
                    check("going on: not after its look chose to rest", given)
                    r.shaken(now: u + 1); let shook = r.pastimePaused == nil
                    r.dizzyUntil = .distantPast; r.pettedUntil = .distantPast; r.nextPastime = u; r.passTime(now: u + 10); let now = r.pastime?.name ?? ""
                    r.arrivedAt = u + 11; r.passTime(now: u + 11); r.drift = [first == now ? stroked : first].filter { $0 != now }
                    r.passTime(now: u + 11 + Model.arrivalTime + 0.1)
                    check("going on: after a stroke too; not after a shake, nor when its look's set no longer has it", afterStroke && shook && !now.isEmpty && r.pastime?.name != now)
                }
                do {    // Scenes in stages, going round for as long as its look chose
                    var asked: [[String: Any]] = []
                    let r = Model(); r.testSend = { asked.append($0) }; r.reduceMotion = { false }
                    // The kite's film: 9 s, sitting down in its first 0.74 s and getting up in its last 0.67 s.
                    let frame: [Any] = [["r", 1, 1, 2, 2, "#336699", 1]]
                    let film = Film(["fps": 15, "seconds": 9, "loop": false, "enter": 0.74, "exit": 0.67, "frames": Array(repeating: frame, count: 135)])!
                    r.remember(film, as: "\(CharacterPack.chosen.id)/kite")
                    let t = r.startedAt
                    // One scene and no rest: it goes round its body.
                    r.applyLook(["id": r.aroundId, "kinds": ["own"], "then": ["kite"], "rest": 0], now: t)
                    var at = t; for _ in 0..<400 { at += 0.1; r.passTime(now: at) }
                    check("one scene and no rest: it goes round, its entry once, then its body", r.pastime?.name == "kite" && r.pastimeRound >= 4
                          && r.pastime.map { abs($0.until.timeIntervalSince($0.began) - (0.74 + Double(r.pastimeRound) * film.body)) < 0.01 } == true)
                    let began = r.pastime!.began
                    let inEntry = r.pastimePosition(film, at: began.addingTimeInterval(0.5)), inBody = r.pastimePosition(film, at: began.addingTimeInterval(0.74 + film.body + 0.3))
                    check("its picture: the entry once, then the body round and round from where the entry ended", abs(inEntry - 0.5) < 0.001 && abs(inBody - 1.04) < 0.001)
                    // Its film comes after it began: its rounds keep in step with the film's body from then on.
                    let late = Model(); late.testSend = { _ in }; late.reduceMotion = { false }
                    late.applyLook(["id": late.aroundId, "kinds": ["own"], "then": ["kite"], "rest": 0], now: t)
                    var l = t; while late.pastime == nil, l < t.addingTimeInterval(60) { l += 0.1; late.passTime(now: l) }
                    let b = late.pastime?.began ?? t, before = late.pastime?.until == b.addingTimeInterval(9)
                    late.remember(film, as: "\(CharacterPack.chosen.id)/kite"); late.passTime(now: b.addingTimeInterval(1))
                    late.passTime(now: b.addingTimeInterval(60))
                    check("a film that comes after the scene began: its rounds follow the film's entry and body, also after a long gap, counted one by one",
                          before && late.pastime.map { abs($0.until.timeIntervalSince(b) - (0.74 + Double(late.pastimeRound) * film.body)) < 0.001 } == true && late.pastimeRound == Int((60 - 0.74) / film.body) + 1)
                    // Two scenes, each with its length, and a rest: nothing is asked; each goes on for its length, then the rest, then the other.
                    r.endPastime(); asked = []
                    r.applyLook(["id": r.aroundId, "kinds": ["own"], "then": ["kite", "coffee"], "lasts": ["kite": 0.5, "coffee": 0.25, "gone": 3], "rest": 60], now: at)
                    let toldLengths = r.lookDone.joined().contains("kite for 0.5 min, coffee for 0.3 min")
                    r.lastPastime = "coffee"; r.nextPastime = at
                    r.passTime(now: at)
                    let start = r.pastime?.began ?? at
                    check("lengths: only for scenes of its set; nothing is asked of the helper while a scene plays; the conversation is told how long",
                          r.pastime?.name == "kite" && r.driftLasts == ["kite": 0.5, "coffee": 0.25] && toldLengths && !asked.contains { ($0["type"] as? String ?? "").hasPrefix("scene") })
                    var roundEnd = r.pastime!.until
                    let body = r.aroundState(now: start.addingTimeInterval(5)).first { $0.key == "your body" }?.value ?? ""
                    check("the look is told how long the scene has played and its length", body == "passing the time: kite, 0.1 min so far of 0.5 min")
                    r.passTime(now: roundEnd.addingTimeInterval(0.01))
                    roundEnd = r.pastime!.until; r.passTime(now: roundEnd.addingTimeInterval(0.01))
                    roundEnd = r.pastime!.until; r.passTime(now: roundEnd.addingTimeInterval(0.01))
                    let thirty = r.pastime?.name == "kite" && r.pastimeRound == 4 && r.pastimeExit == nil      // 0.74 + 3 × 7.59 s = 23.5 s < 30 s
                    roundEnd = r.pastime!.until; r.passTime(now: roundEnd.addingTimeInterval(0.01))       // its 4th round ends at 31.1 s: its 30 s are over
                    let exiting = r.pastime?.name == "kite" && r.pastimeExit == roundEnd && r.mood(at: roundEnd.addingTimeInterval(0.3)) == .pastime
                        && abs(r.pastimePosition(film, at: roundEnd.addingTimeInterval(0.3)) - (9 - 0.67 + 0.3)) < 0.001
                    r.passTime(now: roundEnd.addingTimeInterval(0.68))
                    let resting = r.pastime == nil
                    r.passTime(now: roundEnd.addingTimeInterval(59)); let stillResting = r.pastime == nil
                    r.passTime(now: roundEnd.addingTimeInterval(60.7))
                    check("a scene goes on round by round while its length lasts, then its exit (never cut), its rest, then the other",
                          thirty && exiting && resting && stillResting && r.pastime?.name == "coffee" && start.distance(to: roundEnd) >= 30)
                    // A scene with no length goes on until a look changes it.
                    r.applyLook(["id": r.aroundId, "kinds": ["own"], "then": ["kite", "coffee"], "rest": 60], now: roundEnd.addingTimeInterval(61))
                    var g = roundEnd.addingTimeInterval(61); for _ in 0..<3000 { g += 0.25; r.passTime(now: g) }
                    check("no length: it goes on until the next look", r.pastime?.name == "coffee" && r.driftLasts.isEmpty && r.pastimeRound > 50)
                    r.applyLook(["id": r.aroundId, "kinds": ["own"], "then": ["kite", "coffee"], "lasts": ["coffee": 1], "rest": 60], now: g)
                    roundEnd = r.pastime!.until; r.passTime(now: roundEnd.addingTimeInterval(0.01)); r.passTime(now: roundEnd.addingTimeInterval(0.7))
                    check("a new look's length for the scene playing counts at its round's end", r.pastime == nil)
                    // A look that drops the scene playing ends it at its round's end, not at once.
                    r.nextPastime = roundEnd; r.passTime(now: roundEnd.addingTimeInterval(61))
                    let playing = r.pastime?.name ?? "", mid = roundEnd.addingTimeInterval(62)
                    let other = playing == "kite" ? "coffee" : "kite"
                    r.applyLook(["id": r.aroundId, "kinds": ["sound"], "then": [other], "rest": 600], now: mid)
                    r.passTime(now: mid.addingTimeInterval(0.1)); let notCut = r.pastime?.name == playing
                    roundEnd = r.pastime?.until ?? mid; r.passTime(now: roundEnd.addingTimeInterval(0.01)); r.passTime(now: roundEnd.addingTimeInterval(0.7))
                    check("a look that drops the scene playing: it ends at its round's end, not cut, and what the look chose comes at once, not after its rest",
                          notCut && r.pastime?.name == other)
                    // A hold ends it; the body kept on disk keeps its lengths.
                    r.typing = true; r.passTime(now: roundEnd.addingTimeInterval(1)); r.typing = false
                    let k = Model(); k.drift = nil; k.restoreBody()
                    let keptThen = r.drift, keptLasts = r.driftLasts
                    r.drift = ["kite", "coffee"]; r.driftLasts = ["kite": 7]; r.keepBody()
                    let k2 = Model(); k2.drift = nil; k2.restoreBody()
                    r.drift = keptThen; r.driftLasts = keptLasts; r.keepBody()
                    check("a hold ends the scene; the body is kept across a restart, with its lengths", r.pastime == nil && k.drift == r.drift && k.driftLasts.isEmpty
                          && k2.drift == ["kite", "coffee"] && k2.driftLasts == ["kite": 7])
                    // Between two rounds no moment of standing by: the frame that finds the round over starts the next.
                    r.applyLook(["id": r.aroundId, "kinds": ["own"], "then": ["kite"], "rest": 0], now: roundEnd.addingTimeInterval(2)); r.nextPastime = roundEnd.addingTimeInterval(2)
                    var f = roundEnd.addingTimeInterval(2); while r.pastime?.name != "kite", f < roundEnd.addingTimeInterval(60) { f += 0.25; r.passTime(now: f) }
                    let end = r.pastime?.until ?? f, roundWas = r.pastimeRound
                    let clock = FrameClock(); clock.look(r, now: end.addingTimeInterval(-0.03)); let drawn = clock.frames
                    r.sceneEnded(now: end.addingTimeInterval(-0.01)); let notYet = r.pastimeRound == roundWas
                    r.sceneEnded(now: end.addingTimeInterval(0.02)); clock.look(r, now: end.addingTimeInterval(0.02))
                    check("the frame that finds a round over starts the next at once and draws it, so it never stands by or stops between rounds",
                          roundWas == 1 && notYet && r.pastimeRound == 2 && r.mood(at: end.addingTimeInterval(0.02)) == .pastime && r.pastime?.name == "kite" && clock.frames == drawn + 1)
                }
                try? FileManager.default.removeItem(at: driftLog.file)
                var at = t0.addingTimeInterval(700)
                for _ in 0..<2000 { n.passTime(now: at); if n.mood(at: at) == .pastime { break }; at += 0.1 }
                let during = n.mood(at: at) == .pastime
                n.input = "hi"; n.submit()
                check("a request ends a pastime", during && n.mood(at: at) == .thinking)
                n.passTime(now: at)
                check("none while it is busy", n.pastime == nil)
                let o = Model(); o.testSend = { _ in }; o.reduceMotion = { false }
                check("no look yet: it rests", idle(o, from: 0, minutes: 3).isEmpty)
                o.driftRest = 30; o.drift = ["idle"]; let stood = idle(o, from: 180, minutes: 3)
                check("\"idle\" is a scene like the others, for its length", !stood.isEmpty && stood.allSatisfy { $0.0 == "idle" && (7.9...8.2).contains($0.2 - $0.1) })
                o.drift = ["petted"]; let named = idle(o, from: 360, minutes: 3)
                check("a mood it names plays as the scene of that name, for its length", !named.isEmpty && named.allSatisfy { $0.0 == "petted" && (3.9...4.2).contains($0.2 - $0.1) })
                o.drift = ["gone"]; let gone = idle(o, from: 540, minutes: 2)
                check("a name it no longer has is a rest", o.lastPastime == "gone" && o.boredom.history.summary(for: o.drift, now: o.startedAt + 660)?.contains("gone") != true && !gone.contains { $0.0 == "gone" } && o.nextPastime > o.startedAt.addingTimeInterval(600))
                o.drift = ["kite", "coffee"]; o.driftRest = 0; let busy = idle(o, from: 660, minutes: 1)
                check("with no rest the scenes follow one another with no gap", busy.count >= 5 && zip(busy, busy.dropFirst()).allSatisfy { $1.1 == $0.2 && $0.0 != $1.0 })
                // One scene and no rest: nothing to decide, so it goes round without a break, whether its film loops or not.
                o.films["octopus/petted"] = Film(["name": "petted", "seconds": 1, "fps": 15, "loop": true, "frames": (0..<15).map { _ in [["r", 0, 0, 1, 1, "#ffffff", 1]] }])
                @MainActor func straightOn(_ name: String, from: Date) -> (still: Bool, began: [Date]) {
                    o.drift = [name]; o.passTime(now: from); var still = o.mood(at: from) == .pastime, began: [Date] = []
                    for tenth in 1...600 { let now = from.addingTimeInterval(Double(tenth) / 10); o.passTime(now: now); if o.mood(at: now) != .pastime || o.pastimeNow != name { still = false }; if let b = o.pastime?.began, began.last != b { began.append(b) } }
                    return (still, began)
                }
                let round = straightOn("petted", from: o.startedAt.addingTimeInterval(800)), again = straightOn("kite", from: o.startedAt.addingTimeInterval(900))
                check("with no rest one scene goes on without a break, round after round, never begun again", round.still && round.began.count == 1 && again.still && again.began.count == 1 && o.pastimeRound >= 6)

                let d = Model(); var sent: [[String: Any]] = []; d.testSend = { sent.append($0) }
                let file = URL(fileURLWithPath: "/tmp/a b.pdf")
                check("a dropped file is attached once, web links are not", d.attach([file, file, URL(string: "https://example.com/x")!]) && d.attachments == ["/tmp/a b.pdf"] && d.showsCloud)
                check("a web link alone is refused", !d.attach([URL(string: "https://example.com/x")!]))
                do {    // A folder with a character.json is offered as a character, and only the card's Add puts it in place.
                    let fm = FileManager.default, base = fm.temporaryDirectory.appending(path: "ca-offer-\(ProcessInfo.processInfo.processIdentifier)")
                    defer { try? fm.removeItem(at: base) }
                    let kit = base.appending(path: "kit"), plain = base.appending(path: "plain"), linked = base.appending(path: "linked")
                    for f in [kit, plain, linked] { try? fm.createDirectory(at: f, withIntermediateDirectories: true) }
                    try? Data("{}".utf8).write(to: kit.appending(path: "character.json"))
                    try? fm.createSymbolicLink(at: linked.appending(path: "character.json"), withDestinationURL: kit.appending(path: "character.json"))
                    let c = Model(); var out: [[String: Any]] = []; c.testSend = { out.append($0) }
                    let kitPath = kit.standardizedFileURL.path(percentEncoded: false)
                    let offered = c.attach([kit]) && c.attachments.isEmpty && out.last?["type"] as? String == "offer_character" && out.last?["folder"] as? String == kitPath && c.characterOffer?.stage == .checking
                    c.addOfferedCharacter(); let noEarly = out.count == 1
                    c.receive(["type": "character_offer", "folder": "/elsewhere", "ok": true, "id": "kit"]); let foreign = c.characterOffer?.stage == .checking
                    c.receive(["type": "character_offer", "folder": kitPath, "ok": true, "id": "kit", "title": "Kit", "titleUk": "Кіт", "scenes": 30, "worn": 2])
                    let ready = c.characterOffer?.stage == .ready && c.characterOffer?.name == "Kit" && out.count == 1
                    c.addOfferedCharacter()
                    let asked = out.last?["type"] as? String == "install_character" && out.last?["folder"] as? String == kitPath && c.characterOffer?.stage == .adding
                    c.receive(["type": "character_installed", "folder": "/elsewhere", "ok": true, "id": "kit"]); let foreignDone = c.characterOffer?.stage == .adding && out.last?["id"] as? String == "kit"
                    c.receive(["type": "character_installed", "folder": kitPath, "ok": true, "id": "kit"])
                    let plainAttached = c.attach([plain]) && c.attachments.count == 1, linkAttached = Model.characterFolder([linked]) == nil, twoAttached = Model.characterFolder([kit, plain]) == nil
                    check("a dropped character folder is offered on a card, checked first; only its Add installs it; a plain folder, a linked character.json or two folders are files",
                          offered && noEarly && foreign && ready && asked && foreignDone && c.characterOffer?.stage == .added && plainAttached && linkAttached && twoAttached)
                    let bad = Model(); bad.testSend = { _ in }; _ = bad.attach([kit])
                    bad.receive(["type": "character_offer", "folder": kitPath, "ok": false, "why": "no idle"]); bad.addOfferedCharacter()
                    check("one that isn't whole says why and can't be added", bad.characterOffer?.stage == .failed && bad.characterOffer?.why == "no idle")
                    let lost = Model(); lost.testSend = { _ in }; _ = lost.attach([kit]); lost.characterLost()
                    let instead = Model(); instead.testSend = { _ in }; _ = instead.attach([kit]); instead.attachInstead()
                    check("the helper stopping ends the card; attached instead, it is a folder like any other",
                          lost.characterOffer?.stage == .failed && instead.characterOffer == nil && instead.attachments == [kitPath] && lost.showsCloud)
                }
                d.typed = "weather"; d.sendTyped()
                let message = sent.last ?? [:]
                check("the path goes with the next request, which Claude answers", message["files"] as? [String] == ["/tmp/a b.pdf"] && message["quick"] == nil && d.attachments.isEmpty)

                m.leftAt = Date(); check("leaving wins", m.mood == .leaving)
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }
}
