// The sketchbook: the scenes written for one character at the user's asking, each a small script (the
// helper turns it into a film; the app never runs it), with what the user made of it, and the lessons
// the mascot wrote for itself from the ones it took out. Every scene it makes stays until the conversation
// removes it (remove_scene, when the user doesn't like it), with the reason; an assigned scene can serve as a comparison.
import Foundation

struct Sketch: Codable, Equatable {
    enum State: String, Codable { case kept, rejected }
    var name: String, about: String, when: [String], script: String
    var occasions = ""           // what it suits, in its own words
    var reflected = false
    var state = State.kept, shown = 0, reason = "", made = Date()
    var uses: [String] = []      // the app's moments it is done at (Repertoire.events): then it can't be taken out

    init(name: String, about: String, when: [String], script: String) { self.name = name; self.about = about; self.when = when; self.script = script }
    // A file written before a field existed still reads: what is missing takes its usual value.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name); script = try c.decode(String.self, forKey: .script)
        about = (try? c.decode(String.self, forKey: .about)) ?? ""; when = (try? c.decode([String].self, forKey: .when)) ?? ["any"]
        state = (try? c.decode(State.self, forKey: .state)) ?? .kept;      // "trial", from before, reads as kept
        reflected = (try? c.decode(Bool.self, forKey: .reflected)) ?? false
        shown = (try? c.decode(Int.self, forKey: .shown)) ?? 0
        reason = (try? c.decode(String.self, forKey: .reason)) ?? ""; made = (try? c.decode(Date.self, forKey: .made)) ?? Date()
        uses = (try? c.decode([String].self, forKey: .uses)) ?? []
        occasions = (try? c.decode(String.self, forKey: .occasions)) ?? ""
    }
}

@MainActor final class Sketchbook {
    static let most = 60, longestScript = 60_000, longestLessons = 3000
    private let folder: URL?                   // nil: kept in memory only (tests)
    private(set) var character = ""
    private(set) var scenes: [Sketch] = []
    private(set) var lessons = ""
    private struct Stored: Codable {
        var scenes: [Sketch] = [], lessons = ""
        var lost = 0                             // scenes in the file that couldn't be read
        enum CodingKeys: CodingKey { case scenes, lessons }
        private struct One: Decodable { let scene: Sketch?; init(from decoder: Decoder) throws { scene = try? Sketch(from: decoder) } }
        init(scenes: [Sketch], lessons: String) { self.scenes = scenes; self.lessons = lessons }
        // Scene by scene: one that can't be read doesn't take the others with it.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self), all = try c.decode([One].self, forKey: .scenes)
            scenes = all.compactMap(\.scene); lost = all.count - scenes.count
            lessons = (try? c.decode(String.self, forKey: .lessons)) ?? ""
        }
    }
    private var saving: DispatchWorkItem?

    init(folder: URL?) { self.folder = folder }
    private var file: URL? { folder == Setup.profile.library ? Setup.profile.file("sketchbook", character) : folder?.appending(path: character + ".json") }

    // Each character has its own; opening another one's leaves this one as it was saved.
    func open(_ id: String) {
        guard id != character, id.range(of: "^[a-z0-9-]{1,30}$", options: .regularExpression) != nil else { return }
        if saving != nil { save() }
        character = id; scenes = []; lessons = ""
        // A book that can't be read, or only in part, is kept aside before anything is written over it.
        guard let file, let stored = Store.load(Stored.self, from: file) else { return }
        if stored.lost > 0 { Store.setAside(file, copy: true) }
        scenes = stored.scenes.filter { Performance.cleanName($0.name) == $0.name && $0.script.count <= Self.longestScript }.suffix(Self.most).map { s in
            var s = s; s.when = s.when.filter(Repertoire.tags.contains); if s.when.isEmpty { s.when = ["any"] }; s.about = String(s.about.prefix(200))
            s.uses = s.state == .kept ? s.uses.filter(Repertoire.events.contains) : []; return s
        }
        lessons = String(stored.lessons.prefix(Self.longestLessons))
    }
    private func save() {
        saving?.cancel(); saving = nil
        guard let file else { return }
        Store.save(Stored(scenes: scenes, lessons: lessons), to: file)
    }
    // Only a count changed: the whole book needn't be written while the scene is playing.
    private func saveSoon() {
        guard saving == nil else { return }
        let later = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.save() } }
        saving = later
        DispatchQueue.main.asyncAfter(deadline: .now() + 20, execute: later)
    }

    // A scene just written goes in. One of the same name stays, and the new one is called "… two".
    // retire: one its look named to let go for it, when it is not one a moment uses.
    @discardableResult func add(name: String, about: String, when: [String], occasions: String = "", script: String, retire: String? = nil, reflected: Bool = false, preserving: String? = nil) -> Sketch? {
        guard var clean = Performance.cleanName(name), !script.isEmpty, script.count <= Self.longestScript else { return nil }
        if scenes.contains(where: { $0.name == clean && $0.state == .kept }) {
            guard let free = ["two", "three", "four", "five"].map({ "\(clean) \($0)" }).first(where: { n in Performance.cleanName(n) == n && !scenes.contains { $0.name == n } }) else { return nil }
            clean = free
        }
        scenes.removeAll { $0.name == clean }
        // Only while there is still no room: one removed meanwhile made it, and the named one stays.
        if let retire, retire != preserving, full, let i = scenes.firstIndex(where: { $0.name == retire && $0.uses.isEmpty && $0.state != .rejected }) { scenes.remove(at: i) }
        let tags = when.filter(Repertoire.tags.contains)
        var new = Sketch(name: clean, about: String(about.prefix(200)), when: tags.isEmpty ? ["any"] : tags, script: script)
        new.reflected = reflected
        new.occasions = String(occasions.prefix(200))
        scenes.append(new)
        // Room is made by letting go of the oldest that was removed, then the oldest no moment uses.
        while scenes.count > Self.most, let i = scenes.firstIndex(where: { $0.state == .rejected }) ?? scenes.firstIndex(where: { $0.uses.isEmpty && $0.name != clean && $0.name != preserving }) { scenes.remove(at: i) }
        if scenes.count > Self.most { scenes.removeAll { $0.name == clean }; save(); return nil }
        save(); return new
    }
    // One it can show: any not removed.
    func named(_ name: String) -> Sketch? { scenes.first { $0.name == name && $0.state != .rejected } }
    // A removed scene is not shown again; it stays in the book, with the reason, as something to learn from.
    @discardableResult func reject(_ name: String, reason: String = "") -> Bool {
        guard let i = scenes.firstIndex(where: { $0.name == name && $0.state != .rejected }), scenes[i].uses.isEmpty else { return false }
        scenes[i].state = .rejected; scenes[i].reason = String(reason.prefix(200)); save(); return true
    }
    // Shown once more.
    func played(_ name: String) {
        guard let i = scenes.firstIndex(where: { $0.name == name && $0.state != .rejected }) else { return }
        scenes[i].shown += 1; saveSoon()
    }
    // A kept scene given to one of the app's moments, or taken from it. One scene per moment.
    func use(_ name: String, for event: String, on: Bool) -> Bool {
        guard let i = scenes.firstIndex(where: { $0.name == name && $0.state == .kept }), Repertoire.events.contains(event) else { return false }
        if on { for j in scenes.indices { scenes[j].uses.removeAll { $0 == event } } }
        scenes[i].uses.removeAll { $0 == event }
        if on { scenes[i].uses.append(event) }
        save(); return true
    }
    func forEvent(_ event: String) -> Sketch? { scenes.first { $0.state == .kept && $0.uses.contains(event) } }
    var kept: [Sketch] { scenes.filter { $0.state == .kept } }
    // Full: as many made as it keeps, not counting those removed (they go first to make room).
    var made: Int { scenes.filter { $0.state != .rejected }.count }
    var full: Bool { made >= Self.most }
    // One that can be let go for a new one: in the book, and no moment uses it.
    func mayRetire(_ name: String) -> Bool { scenes.contains { $0.name == name && $0.uses.isEmpty } }
    // Taken out of the book at the user's word; not one a moment uses.
    @discardableResult func remove(_ name: String) -> Bool {
        guard let i = scenes.firstIndex(where: { $0.name == name }), scenes[i].uses.isEmpty else { return false }
        scenes.remove(at: i); save(); return true
    }
    func setLessons(_ text: String) { lessons = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longestLessons)); save() }

    // For the scene writer: the scenes it took out with their reasons, and a couple of scenes to go by.
    // Playback counts alone are not endorsements. Only compare with a kept
    // performance assigned to an occasion and actually shown.
    var comparison: String? {
        scenes.last { $0.state == .kept && !$0.uses.isEmpty && $0.shown > 0 && $0.script.utf16.count <= 6000 }?.script
    }
    var judged: [[String: Any]] { scenes.filter { $0.state == .rejected }.suffix(24).map { ["verdict": $0.state.rawValue, "reason": $0.reason, "about": $0.about.isEmpty ? $0.name : $0.about, "script": $0.script] } }
    // An example can inform the writer, never select the action. Prefer a
    // shared name or multiple shared words over an unrelated recent script.
    func examples(for movement: String, excluding source: String? = nil) -> [String] {
        func words(_ value: String) -> Set<String> {
            Set(value.lowercased().split { !$0.isLetter && !$0.isNumber }.filter { $0.count >= 4 }.map(String.init))
        }
        let candidates = scenes.filter { $0.state == .kept && $0.script != source && $0.script.utf16.count <= 6000 }
        let wanted = words(movement)
        var best: Sketch?, score = 1
        for scene in candidates where !wanted.isEmpty {
            let name = words(scene.name)
            let shared = wanted.intersection(name.union(words(scene.about))).count
            // The author supplies associations even when the action has
            // different wording. Retain direct matches ahead of associations.
            let occasions = words(scene.occasions).union(scene.uses)
            let related = wanted.intersection(occasions).count
            let exact = !name.isEmpty && name.isSubset(of: wanted)
            let rank = exact ? 10 + shared : shared >= 2 ? 5 + shared : min(4, shared + related)
            if rank >= score && rank > 1 { best = scene; score = rank }
        }
        guard let best else { return candidates.suffix(2).map(\.script) }
        return candidates.filter { $0.name != best.name }.suffix(1).map(\.script) + [best.script]
    }
    var examples: [String] { scenes.filter { $0.state == .kept }.suffix(2).map(\.script) }
}
