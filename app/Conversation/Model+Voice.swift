import Foundation

// Part of the Model (Model.swift): the plain facts about the moment, and the app's own plain lines.
// Words in the character's own voice come only from the conversation.
@MainActor extension Model {
    // How the creature is right now, worked out from what the app already knows. Sent with each request
    // and each line, as facts; how it shows is up to the character.
    // Plain facts about the moment, never what to feel about them: the conversation draws its own conclusions.
    func recentFacts(now: Date) -> [String: String] {
        var f: [String: String] = [:]
        if now < pettedUntil.addingTimeInterval(60) { f["stroked"] = "about a minute ago" }
        let recent = recentRequests.filter { now.timeIntervalSince($0.at) < 600 }
        // The same request again: how many times, and since when.
        if let last = recent.last, case let same = recent.filter({ $0.text == last.text }), same.count > 1, let first = same.first {
            let n = same.count, nth = n == 2 ? "2nd" : n == 3 ? "3rd" : "\(n)th"
            f["repeated"] = "the same request, \(nth) time in \(Rhythm.span(now.timeIntervalSince(first.at)))"
        }
        // The pace, beside what is usual for this user: numbers, never a verdict.
        f.merge(rhythm.facts(now: now, quiet: Self.quietHours)) { a, _ in a }
        let overdue = boardCapability.cards().filter { $0.state != "resolved" && $0.outdated(today: BoardMemory.dayKey(now)) }.count
        if overdue > 0 { f["overdue stickers"] = "\(overdue)" }
        return f
    }

    // A line said by the app: "what" is what happened or what the line must say (with every number and
    // name in it), "plain" the app's own words for when the character's don't come. "show" puts it up.
    // Who it is, for the instructions: the character, its names, he or she from the voice.
    func sendPersona() {
        let pack = CharacterPack.chosen
        send(["type": "characters"])      // which characters of the user's own making there are
        send(["type": "character", "pack": pack.id, "chosen": CharacterText.chosenId, "creature": pack.creature, "body": pack.bodyText, "name": Persona.name, "nameUk": Persona.nameUk, "gender": Persona.gender,
              "kept": book.kept.map { ["name": $0.name, "about": $0.about, "occasions": $0.occasions] },      // the new scenes it may name in its stage line
              "removed": CharacterPack.removed(pack.id).filter(CharacterPack.mayRemove).sorted()])      // its own scenes taken out in Settings: not offered
    }
    // One of the character's own scenes taken out in Settings, or put back: if it is playing it stops, a look's plan
    // drops it, and the conversation and looks are told the scenes it has now.
    func setSceneRemoved(_ name: String, _ out: Bool) {
        guard CharacterPack.setRemoved(name, of: CharacterPack.chosen.id, out) else { return }
        if out {
            if pastime?.name == name { endPastime() }
            if askedMood?.mood == .pastime, askedMood?.name == name { askedMood = nil }
            if drift?.contains(name) == true { drift?.removeAll { $0 == name }; if drift?.isEmpty == true { drift = nil }; driftLasts[name] = nil; keepBody() }; if pastimePaused?.name == name { pastimePaused = nil }
        }
        objectWillChange.send(); sendPersona()
    }
    // Another character chosen: what the old one played or was about to play goes, as the new one may have no such scene
    // (it would fall back to its idle anyway); then it says hello in its own voice.
    func characterChanged() {
        sceneWaiting.removeAll(); drift = nil; pastime = nil; pastimePaused = nil; performance = nil; sceneLater = nil; lookAnswer = nil; lookFloor = aroundId + 1      // a look still out answers for the old one
        try? FileManager.default.removeItem(at: Self.bodyFile)
        if askedMood?.mood == .pastime { askedMood = nil }
        // It begins a conversation of its own (the helper ends the last one's at sendPersona); what is remembered stays.
        endNonverbal(); lookDone = []
        forgetContext(); startedFresh = Self.clock() + ", another character"
        if busy && requestPrivate { privateTalk = true }      // a private request still on its way starts the new one
        clearAnswer(); modelName = ""
        voiceChanged()
    }
    // Another voice chosen: only its model stays in memory, it says hello in it, and he or she follows.
    func voiceChanged() {
        speaker.languageChanged(); sendPersona()
        speaker.say(Self.voiceSample, always: true)
    }

    // What a newly chosen voice or character says.
    static var voiceSample: String { Language.pick("Hi, I'm \(Persona.name). Let's have some fun together!", "Привіт, я \(Persona.nameUk). Давай розважатися разом!") }
}
