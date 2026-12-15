// A character shared as a folder (character.json, character.js, character.md, scenes/, worn/), dropped on the mascot:
// the helper checks it in the shut-away player and nothing is copied until the user clicks Add on its card
// (sketch.mjs offer and install; PROTOCOL.md offer_character, install_character).
import Foundation

struct CharacterOffer: Equatable {
    enum Stage: Equatable { case checking, ready, adding, added, failed }
    let folder: String
    var stage = Stage.checking
    var id = "", title = "", titleUk = "", about = "", why = ""
    var scenes = 0, worn = 0
    var replaces = false
    var name: String { Language.pick(title.isEmpty ? id : title, titleUk.isEmpty ? (title.isEmpty ? id : title) : titleUk) }
}

extension Model {
    // A folder with a character.json of its own (a plain file, not a link) is a character, not a file to talk about.
    static func characterFolder(_ urls: [URL]) -> String? {
        guard urls.count == 1, let url = urls.first, url.isFileURL else { return nil }
        let path = url.standardizedFileURL.path(percentEncoded: false)
        let manifest = (path as NSString).appendingPathComponent("character.json")
        guard let a = try? FileManager.default.attributesOfItem(atPath: manifest), a[.type] as? FileAttributeType == .typeRegular,
              let d = try? FileManager.default.attributesOfItem(atPath: path), d[.type] as? FileAttributeType == .typeDirectory else { return nil }
        return path
    }
    func offerCharacter(_ folder: String) {
        if !busy { clearAnswer() }      // an answer on its way isn't wiped; the card waits above it
        characterOffer = CharacterOffer(folder: folder)
        if testSend == nil { _ = try? connect() }
        send(["type": "offer_character", "folder": folder])
    }
    // Not a character to add after all: it is given as a folder, like any other dropped.
    func attachInstead() {
        guard let o = characterOffer, o.stage != .adding else { return }
        characterOffer = nil
        if !attachments.contains(o.folder) && attachments.count < 20 { attachments.append(o.folder) }
        if !busy { notice("files", Self.filesFacts([o.folder])) }
    }
    // The helper stopped: what it was checking or adding is lost, and the card says so.
    func characterLost() {
        guard var o = characterOffer, o.stage == .checking || o.stage == .adding else { return }
        o.stage = .failed; o.why = Language.pick("my helper stopped. Drop it again.", "мій помічник зупинився. Перетягніть ще раз."); characterOffer = o
    }
    // Only the card's own click adds it.
    func addOfferedCharacter() {
        guard var o = characterOffer, o.stage == .ready else { return }
        o.stage = .adding; characterOffer = o
        if testSend == nil { _ = try? connect() }
        send(["type": "install_character", "folder": o.folder, "id": o.id])
    }
    func characterOffered(_ m: [String: Any]) {
        guard var o = characterOffer, o.stage == .checking, m["folder"] as? String == o.folder else { return }
        let s = { (k: String) in String((m[k] as? String ?? "").prefix(200)) }
        o.id = s("id"); o.title = s("title"); o.titleUk = s("titleUk"); o.about = s("about"); o.why = s("why")
        o.scenes = m["scenes"] as? Int ?? 0; o.worn = m["worn"] as? Int ?? 0; o.replaces = m["replaces"] as? Bool == true
        o.stage = m["ok"] as? Bool == true && CharacterText.valid(o.id) ? .ready : .failed
        characterOffer = o
    }
    func characterInstalled(_ m: [String: Any]) {
        guard var o = characterOffer, o.stage == .adding, m["folder"] as? String == o.folder, m["id"] as? String == o.id else { return }
        if m["ok"] as? Bool == true { o.stage = .added; if o.replaces { forgetFilms(of: o.id) } } else { o.stage = .failed; o.why = String((m["why"] as? String ?? "").prefix(200)) }
        characterOffer = o
    }
}
