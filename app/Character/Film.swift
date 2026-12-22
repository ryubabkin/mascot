// A film: one scene of the mascot as frames, each a list of rectangles, ovals and lines on its grid.
// The helper makes it by running the scene's script shut away from everything (bridge/player.mjs); the
// app never runs a script. What arrives is data, and it is checked again here before anything is drawn.
// This is the only way the mascot is drawn: every character is a set of scripts (assistant/scripts/, and the
// user's own in the app's data folder).
import SwiftUI

struct Film: Equatable {
    static func colour(_ hex: String?) -> Color? {
        guard let hex, hex.utf8.count == 7, hex.hasPrefix("#"), hex.dropFirst().allSatisfy(\.isHexDigit), let v = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return Color(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
    struct Shape: Equatable {
        enum Kind { case rect, oval, line, shadow }
        var kind: Kind, box = CGRect.zero, points: [CGPoint] = [], colour = Color.clear, amount = 1.0    // amount: how solid it is, a line's width, or how much of the shadow shows
    }
    var name: String, seconds: Double, loop: Bool, frames: [[Shape]]
    // Stages: seconds of entry at its start and of exit at its end; between them the body, which goes round
    // for as long as its look gave it. Neither: the whole film is the body.
    var enter = 0.0, exit = 0.0
    var body: Double { seconds - enter - exit }
    var about = "", when: [String] = [], occasions = ""      // a written scene says what it shows, when it fits and what it suits
    var penTip: CGPoint?  // First frame, measured from the window anchor in AppKit points.
    // Older packs draw a pencil around the original whiteboard contact. Snap to the
    // nearest small pixel within half a grid cell, or keep the original contact.
    @MainActor var drawingTip: CGPoint { contactTip ?? Whiteboard.pen }
    @MainActor var contactTip: CGPoint? {
        if let penTip { return penTip }
        let original = Whiteboard.pen
        var best = original, distance = 4.5
        for shape in frames[0] where shape.kind == .rect && max(shape.box.width, shape.box.height) <= 1 {
            let point = CGPoint(x: (shape.box.midX - 8) * 9, y: 102 - shape.box.midY * 9)
            let gap = hypot(point.x - original.x, point.y - original.y)
            if gap < distance { best = point; distance = gap }
        }
        return distance < 4.5 ? best : nil
    }
    var looksAround = false      // a scene that watches nothing itself: its eyes may follow the pointer while it plays
    private(set) var changes: [Bool] = []     // whether each frame differs from the one before it (the first: from the last)

    static let fps = 15.0, longest = 12.0, perFrame = 401, mostPoints = 40
    static let kept = 80                      // films kept in memory; the oldest goes first
    static let retry = 30.0                   // a film that couldn't be made is not asked for again this soon

    // {"name", "seconds", "fps": 15, "loop", "frames": [[["s", shown], ["r" | "e", x, y, w, h, "#rrggbb", alpha], ["l", [[x, y], ...], "#rrggbb", width], ...], ...]}
    init?(_ any: Any?) {
        guard let d = any as? [String: Any], (d["fps"] as? NSNumber)?.doubleValue == Self.fps, let seconds = (d["seconds"] as? NSNumber)?.doubleValue, (1...Self.longest).contains(seconds),
              let raw = d["frames"] as? [[Any]], raw.count == Int((seconds * Self.fps).rounded()) else { return nil }
        func number(_ v: Any, _ range: ClosedRange<Double>) -> Double? { (v as? NSNumber).map(\.doubleValue).flatMap { $0.isFinite && range.contains($0) ? $0 : nil } }
        if let tip = d["penTip"] as? [Any], tip.count == 2,
           let x = number(tip[0], -8...24), let y = number(tip[1], -11...11) {
            penTip = CGPoint(x: (x - 8) * 9, y: 102 - y * 9)
        }
        let frames = raw.map { frame in frame.prefix(Self.perFrame).compactMap { any -> Shape? in
            guard let c = any as? [Any], let op = c.first as? String else { return nil }
            if op == "s", c.count == 2, let shown = number(c[1], 0...1) { return Shape(kind: .shadow, amount: shown) }
            if op == "r" || op == "e", c.count == 7, let x = number(c[1], -64...64), let y = number(c[2], -64...64), let w = number(c[3], 0.01...40), let h = number(c[4], 0.01...40),
               let colour = Film.colour(c[5] as? String), let a = number(c[6], 0...1) {
                return Shape(kind: op == "r" ? .rect : .oval, box: CGRect(x: x, y: y, width: w, height: h), colour: colour, amount: a)
            }
            if op == "l", c.count == 4, let pts = c[1] as? [[Any]], let colour = Film.colour(c[2] as? String), let width = number(c[3], 0.05...2) {
                let points = pts.prefix(Self.mostPoints).compactMap { p -> CGPoint? in
                    guard p.count == 2, let x = number(p[0], -64...64), let y = number(p[1], -64...64) else { return nil }
                    return CGPoint(x: x, y: y)
                }
                return points.count >= 2 ? Shape(kind: .line, points: points, colour: colour, amount: width) : nil
            }
            return nil
        } }
        guard frames.contains(where: { $0.contains { $0.kind != .shadow } }) else { return nil }
        let enter = (d["enter"] as? NSNumber)?.doubleValue ?? 0, exit = (d["exit"] as? NSNumber)?.doubleValue ?? 0
        if enter.isFinite, exit.isFinite, enter >= 0, exit >= 0, seconds - enter - exit >= 1 { self.enter = enter; self.exit = exit }
        name = String((d["name"] as? String ?? "").prefix(40)); self.seconds = seconds; loop = d["loop"] as? Bool ?? false; self.frames = frames
        about = String((d["about"] as? String ?? "").prefix(200)); occasions = String((d["occasions"] as? String ?? "").prefix(200)); looksAround = d["looksAround"] as? Bool ?? false; when = (d["when"] as? String ?? "").lowercased().split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
        changes = frames.indices.map { frames[$0] != frames[$0 == 0 ? frames.count - 1 : $0 - 1] }
    }

    static let longestWait = 1.0
    // How long until the picture next changes, from this far into it: most frames of a quiet scene are
    // the same as the one before, and there is nothing to draw again until one differs. Never longer
    // than a second, so that whatever else changes is seen soon.
    func wait(from position: Double, round: Bool = false) -> Double {
        let going = loop || round
        var at = position
        if going { at = position.truncatingRemainder(dividingBy: seconds); if at < 0 { at += seconds } }
        let now = max(0, Int(at * Self.fps))
        for ahead in 1...Int(Self.longestWait * Self.fps) {
            let i = now + ahead
            if i >= frames.count && !going { break }                    // it holds its last picture from here on
            if changes[i % frames.count] { return max(0.02, Double(i) / Self.fps - at) }
        }
        return Self.longestWait
    }

    // What shows this far into it. One that repeats goes round; one that doesn't holds its last picture.
    // "round": go round whatever the film says (a mood whose beginning the app doesn't keep).
    func frame(at position: Double, round: Bool = false) -> [Shape] {
        var at = position
        if loop || round { at = position.truncatingRemainder(dividingBy: seconds); if at < 0 { at += seconds } }
        return frames[max(0, min(frames.count - 1, Int(at * Self.fps)))]
    }
}

// Draws one frame of a film where the mascot's own picture is: the same size, the grid's origin in the
// same place (8 points in and 78 down, plus the room at each side), so one can stand in for the other.
struct FilmView: View {
    var shapes: [Film.Shape]
    var spare = Mascot.room
    var shadow = true
    var above = 0.0             // more room over its head than the creature's own 160 x 180 picture has

    var body: some View {
        Canvas { g, _ in
            let u = 9.0, left = 8 + spare, top = 78.0 + above, ground = top + 9 * u
            let shown = shapes.first { $0.kind == .shadow }?.amount ?? 1, sunk = 1 - shown
            if shadow { g.fill(Path(ellipseIn: CGRect(x: spare + 24 + 50 * sunk, y: ground - 3, width: 112 - 100 * sunk, height: 8)), with: .color(.black.opacity(0.16))) }
            for s in shapes {
                switch s.kind {
                case .rect, .oval:
                    let r = CGRect(x: left + s.box.minX * u, y: top + s.box.minY * u, width: s.box.width * u, height: s.box.height * u)
                    g.fill(s.kind == .rect ? Path(r) : Path(ellipseIn: r), with: .color(s.colour.opacity(s.amount)))
                case .line:
                    var p = Path()
                    p.addLines(s.points.map { CGPoint(x: left + $0.x * u, y: top + $0.y * u) })
                    g.stroke(p, with: .color(s.colour), style: StrokeStyle(lineWidth: s.amount * u, lineCap: .round, lineJoin: .round))
                case .shadow: break
                }
            }
        }
        .frame(width: 160 + 2 * spare, height: 180 + above)
    }
}

// The creature anywhere outside its own window (a game): from its film. "source" is the model's, set once it is up.
struct Creature: View {
    @MainActor static var source: ((Mood, Date, Int) -> [Film.Shape])?
    var mood: Mood, time: Double, look = 0.0, shadow = true

    var body: some View {
        FilmView(shapes: Self.source?(mood, Date(timeIntervalSinceReferenceDate: time), look > 0 ? 1 : look < 0 ? -1 : 0) ?? [], spare: 0, shadow: shadow)
    }
}

// Films from the last run, kept on disk so the mascot is there at once at the next start, before the helper
// has drawn anything, and while it can't be reached. They are only what the helper sent, read again through
// the same check as a new one, and each is drawn afresh the first time it is needed in a run.
struct FilmCache {
    var folder: URL?
    // The shipped characters' idle and arrival films, made at build time (bridge/first-films.mjs): what shows at the very
    // first start, before the helper has drawn anything. Read only when the user's own folder has none.
    var shipped: URL? = nil
    static var inApp: URL? { Bundle.main.resourceURL?.appending(path: "films", directoryHint: .isDirectory) }
    func file(_ key: String, in folder: URL?) -> URL? {
        let name = key.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "-" ? String($0) : "_" }.joined()
        return name.isEmpty || name.count > 120 ? nil : folder?.appending(path: name + ".json")
    }
    private func file(_ key: String) -> URL? { file(key, in: folder) }
    func read(_ key: String) -> Film? {
        for place in [folder, shipped] {
            guard let file = file(key, in: place), let data = try? Data(contentsOf: file), data.count < 8_000_000, let raw = try? JSONSerialization.jsonObject(with: data) else { continue }
            if let film = Film(raw) { return film }
        }
        return nil
    }
    func write(_ key: String, _ raw: Any?) {
        guard let folder, let file = file(key), let raw, JSONSerialization.isValidJSONObject(raw), let data = try? JSONSerialization.data(withJSONObject: raw) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }
    // Every film with a thing of this name in its key (the key's words are joined by "_" in the file name).
    // Every film of one character: a character put in place again is drawn afresh.
    func forget(character id: String) {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for f in files where (f.hasSuffix(".json") || f.hasSuffix(".film")) && f.hasPrefix(id + "_") { try? FileManager.default.removeItem(at: folder.appending(path: f)) }
    }
    func forget(wearing name: String) {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for f in files where (f.hasSuffix(".json") || f.hasSuffix(".film")) && f.dropLast(5).split(separator: "_").contains(Substring(name)) { try? FileManager.default.removeItem(at: folder.appending(path: f)) }
    }
}
