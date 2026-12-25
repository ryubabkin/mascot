// The sticky-note board on the desktop. Its cards are a Markdown note in the vault, in the Obsidian
// Kanban plugin's format, written by the assistant's board tools (bridge/board-tools.mjs) or by the
// user in Obsidian; this file only reads it. Each card is a paper note on the desktop, behind every
// window, placed a little at random like a real board and dragged by hand. Where each note sits is
// kept here, not in the vault. The board lives on one desktop (Space): windows that belong to one
// slide in with it, while those on every desktop are drawn only after the switch. It is the desktop
// that was active when the app started, or the one chosen with "Put the board on this desktop".
// Each note is drawn once into a picture, not redrawn live.
import AppKit
import SwiftUI

struct BoardCard: Equatable, Identifiable {
    // The same paper with nothing written on it yet: what the creature brings before it writes.
    var blank: BoardCard { var c = self; c.title = ""; c.comment = ""; c.due = ""; c.number = 0; return c }
    var id: String
    var state: String           // new, active, resolved
    var title: String
    var comment = ""
    var due = ""                // YYYY-MM-DD
    var importance = "normal"   // high, normal or low: how high the note sits on the desktop
    var number = 0              // shown on the note's top left: "#7" (0: not numbered yet)
    var colour = ""             // its paper; "" is plain yellow. The user's colours mark projects or activities

    // The papers (the same list as colours in board-tools.mjs), pale like real sticky notes.
    static let papers: [String: Color] = ["yellow": Color(red: 1.0, green: 0.95, blue: 0.66), "pink": Color(red: 1.0, green: 0.82, blue: 0.86),
        "blue": Color(red: 0.80, green: 0.90, blue: 1.0), "green": Color(red: 0.83, green: 0.95, blue: 0.79), "orange": Color(red: 1.0, green: 0.86, blue: 0.70),
        "purple": Color(red: 0.89, green: 0.83, blue: 1.0), "grey": Color(red: 0.91, green: 0.90, blue: 0.88)]
    // An active note is pinned up; its pin's head has a colour of its own, the same each time it is drawn.
    static let pins: [Color] = [Color(red: 0.88, green: 0.16, blue: 0.18), Color(red: 0.16, green: 0.66, blue: 0.30), Color(red: 0.98, green: 0.80, blue: 0.10),
        Color(red: 0.15, green: 0.42, blue: 0.90), Color(red: 1.0, green: 0.45, blue: 0.70), Color(red: 1.0, green: 0.55, blue: 0.10), Color(red: 0.80, green: 0.15, blue: 0.75),
        Color(red: 0.10, green: 0.70, blue: 0.75), Color(red: 0.55, green: 0.30, blue: 0.85)]
    var paper: Color { Self.papers[colour] ?? Self.papers["yellow"]! }
    var pin: Color { Self.pins[Int(seed / 7 % UInt64(Self.pins.count))] }

    // Red once its date has passed and it isn't resolved.
    func outdated(today: String) -> Bool { !due.isEmpty && state != "resolved" && due < today }

    static let lanes = ["new": "new", "backlog": "new", "in progress": "active", "resolved": "resolved", "done": "resolved"]

    // The same reading as parseBoard in board-tools.mjs.
    static func parse(_ text: String) -> [BoardCard] {
        var cards: [BoardCard] = [], lane: String?, seen = 0, current: Int?
        for line in text.components(separatedBy: "\n") {
            if line.hasPrefix("## ") {
                let name = line.dropFirst(3).trimmingCharacters(in: .whitespaces).lowercased()
                lane = lanes[name] ?? ["new", "active", "resolved"][min(seen, 2)]; seen += 1; current = nil; continue
            }
            if line.hasPrefix("%%") { lane = nil; current = nil; continue }
            if let lane, line.hasPrefix("- ["), line.count > 6 {
                var rest = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
                var id = ""
                if let r = rest.range(of: "\\s\\^[a-z0-9]{4,12}\\s*$", options: .regularExpression) {
                    id = rest[r].trimmingCharacters(in: .whitespaces).dropFirst().description; rest.removeSubrange(r)
                }
                var due = ""
                if let r = rest.range(of: "\\s*@\\{\\d{4}-\\d{2}-\\d{2}\\}", options: .regularExpression) {
                    due = String(rest[r].filter { $0.isNumber || $0 == "-" }); rest.removeSubrange(r)
                }
                // Its number: "#7" (only digits, so not an Obsidian tag), last, where the helper writes it.
                var number = 0
                if let r = rest.range(of: "(^|\\s)#\\d{1,4}\\s*$", options: .regularExpression) {
                    number = Int(rest[r].filter(\.isNumber)) ?? 0; rest.removeSubrange(r); rest = rest.trimmingCharacters(in: .whitespaces)
                }
                // Importance is a tag: #high (or #important, #urgent) or #low.
                var importance = "normal"
                if rest.range(of: "(^|\\s)#(high|important|urgent)\\b", options: [.regularExpression, .caseInsensitive]) != nil { importance = "high" }
                else if rest.range(of: "(^|\\s)#low\\b", options: [.regularExpression, .caseInsensitive]) != nil { importance = "low" }
                rest = rest.replacingOccurrences(of: "(^|\\s)#(high|important|urgent|low)\\b", with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
                // Its paper's colour, a tag: "#colour/green".
                var colour = ""
                if let r = rest.range(of: "(^|\\s)#colou?r/[a-z]+\\b", options: [.regularExpression, .caseInsensitive]) {
                    let name = String(rest[r].split(separator: "/").last ?? "").lowercased()
                    if papers[name] != nil && name != "yellow" { colour = name }
                    rest.removeSubrange(r); rest = rest.trimmingCharacters(in: .whitespaces)
                }
                // A card's lines are joined with <br>: the first is its title, the rest its comment.
                let parts = rest.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive]).components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                let title = parts[0]
                // A card added in Obsidian has no id until the assistant next saves: its title stands in.
                cards.append(BoardCard(id: id.isEmpty ? "t-" + String(title.lowercased().unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xffffff }, radix: 16) : id,
                                       state: lane, title: title, comment: parts.dropFirst().filter { !$0.isEmpty }.joined(separator: "\n"), due: due, importance: importance, number: number, colour: colour))
                current = cards.count - 1; continue
            }
            if let i = current, line.hasPrefix("  "), !line.trimmingCharacters(in: .whitespaces).isEmpty {
                cards[i].comment += (cards[i].comment.isEmpty ? "" : "\n") + line.trimmingCharacters(in: .whitespaces)
            } else if !line.trimmingCharacters(in: .whitespaces).isEmpty { current = nil }
        }
        return cards
    }

    // A stable number from the id: the note's tilt and its place within its area.
    var seed: UInt64 { id.unicodeScalars.reduce(1469598103934665603) { ($0 ^ UInt64($1.value)) &* 1099511628211 } }
    var tilt: Double { Double(seed % 900) / 100 - 4.5 }          // -4.5° to +4.5°

    // Where a note of this state goes on a screen, a bit at random: new on the left, in progress in
    // the middle, resolved on the right.
    // Important notes in the top third, unimportant ones in the bottom third, the rest between.
    static func height(_ importance: String, on screen: CGRect, size: CGSize, at b: Double) -> Double {
        let band = importance == "high" ? 2.0 : importance == "low" ? 0.0 : 1.0
        let middle = screen.minY + screen.height * (band + 0.15 + 0.7 * b) / 3
        return min(max(middle - size.height / 2, screen.minY), screen.maxY - size.height)
    }

    // Which importance a height means, by the third of the screen the note's middle is in.
    static func importance(atMiddle y: Double, on screen: CGRect) -> String {
        let f = (y - screen.minY) / max(screen.height, 1)
        return f >= 2.0 / 3 ? "high" : f < 1.0 / 3 ? "low" : "normal"
    }

    func spot(on screen: CGRect, size: CGSize) -> CGPoint {
        let band: (Double, Double) = state == "active" ? (0.36, 0.64) : state == "resolved" ? (0.68, 0.97) : (0.03, 0.32)
        let a = Double(seed % 1000) / 1000, b = Double((seed / 1000) % 1000) / 1000
        let x = screen.minX + screen.width * (band.0 + (band.1 - band.0) * a) - size.width / 2
        let y = Self.height(importance, on: screen, size: size, at: b)
        return CGPoint(x: min(max(x, screen.minX), screen.maxX - size.width), y: y)
    }
}

struct StickyNote: View {
    let card: BoardCard
    let today: String

    // Not coloured by its state: the paper is the user's colour, a note in
    // progress is pinned up, a done one is crossed out. An overdue date is red.
    var paper: Color { card.paper }
    var done: Bool { card.state == "resolved" }

    var dueText: String {
        guard let date = ISO8601DateFormatter.day.date(from: card.due) else { return "" }
        let f = DateFormatter(); f.locale = Locale(identifier: Language.isUkrainian ? "uk_UA" : "en_GB"); f.setLocalizedDateFormatFromTemplate("d MMM")
        return f.string(from: date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if card.number > 0 { Text("#\(card.number)").font(.custom("Noteworthy-Bold", size: 12)).foregroundStyle(Color(white: 0.45)).padding(.top, -2) }
            Text(card.title).font(.custom("Noteworthy-Bold", size: 15)).lineLimit(3).overlay { if done { CrossOut(line: 21, width: 2.6) } }
            if !card.comment.isEmpty { Text(card.comment).font(.custom("Noteworthy-Light", size: 12)).lineLimit(6).overlay { if done { CrossOut(line: 17, width: 2) } } }
            Spacer(minLength: 0)
            if !dueText.isEmpty { Text(dueText).font(.custom("Noteworthy-Bold", size: 11)).foregroundStyle(card.outdated(today: today) ? Color(red: 0.6, green: 0.1, blue: 0.1) : .secondary) }
        }
        .foregroundStyle(Color(white: 0.18))
        .padding(10)
        .frame(width: BoardWall.paper.width, height: BoardWall.paper.height, alignment: .topLeading)
        .background(paper.shadow(.drop(color: .black.opacity(0.25), radius: 2, x: 1, y: 2)))
        .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.05)).frame(height: 14) }     // the sticky strip
        .overlay(alignment: .top) { if card.state == "active" { Pin(colour: card.pin).offset(y: -6) } }
        .rotationEffect(.degrees(card.tilt))
        .frame(width: BoardWall.window.width, height: BoardWall.window.height)
    }
}

// A done note's text, crossed out with a pen: a bold stroke through the middle of each line, a little
// uneven, as by hand. "line": the font's line height, to know how many lines there are.
struct CrossOut: View {
    let line: CGFloat, width: CGFloat
    var body: some View {
        GeometryReader { g in
            let rows = max(1, Int((g.size.height / line).rounded()))
            Path { p in
                for r in 0..<rows {
                    let y = (CGFloat(r) + 0.55) * g.size.height / CGFloat(rows)
                    p.move(to: CGPoint(x: -3, y: y + 1)); p.addLine(to: CGPoint(x: g.size.width + 3, y: y - 1.5))
                }
            }
            .stroke(Color(red: 0.15, green: 0.15, blue: 0.2).opacity(0.85), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
    }
}

// A push pin seen from above: a round head with a shine, and its shadow on the paper.
struct Pin: View {
    let colour: Color
    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.28)).frame(width: 15, height: 15).offset(x: 3, y: 4).blur(radius: 1.5)
            Circle().fill(RadialGradient(colors: [colour.opacity(0.75), colour, colour.mix(with: .black, by: 0.35)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 10)).frame(width: 16, height: 16)
            Circle().fill(.white.opacity(0.8)).frame(width: 4.5, height: 4.5).offset(x: -3, y: -3)
        }
    }
}

// A picture that lets the window be dragged by it.
final class DraggablePicture: NSImageView { override var mouseDownCanMoveWindow: Bool { true } }

extension Notification.Name { static let boardHere = Notification.Name("boardHere") }

extension ISO8601DateFormatter {
    static let day: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withFullDate]; f.timeZone = .current; return f }()
}

// Which desktop (Space) is showing. macOS has no public way to name one, so these undocumented calls
// are used, as window managers do. If they stop working, the board
// falls back to the desktop showing when it is first drawn. They are looked up when the app runs, not
// bound when it is built: if a macOS update removes one, the app still starts and the board does that.
private enum Private {
    typealias Connection = @convention(c) () -> Int32
    typealias Active = @convention(c) (Int32) -> UInt64
    typealias Spaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    static let handle = dlopen(nil, RTLD_NOW)
    static func find<T>(_ name: String, as: T.Type) -> T? { dlsym(handle, name).map { unsafeBitCast($0, to: T.self) } }
    static let connection = find("CGSMainConnectionID", as: Connection.self)
    static let active = find("CGSGetActiveSpace", as: Active.self)
    static let spaces = find("CGSCopyManagedDisplaySpaces", as: Spaces.self)
}
private func CGSMainConnectionID() -> Int32 { Private.connection?() ?? 0 }
private func CGSGetActiveSpace(_ cid: Int32) -> UInt64 { cid == 0 ? 0 : Private.active?(cid) ?? 0 }
private func CGSCopyManagedDisplaySpaces(_ cid: Int32) -> CFArray { (cid == 0 ? nil : Private.spaces?(cid)?.takeRetainedValue()) ?? ([] as CFArray) }

enum Desktops {
    // The calls were found in this macOS: tells the board whether it can tell desktops apart.
    static var available: Bool { Private.connection != nil && Private.active != nil && Private.spaces != nil }

    struct Space: Equatable { let uuid: String; let normal: Bool }     // normal: a desktop, not a full-screen app

    static var all: [Space] {
        let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? []
        return displays.flatMap { ($0["Spaces"] as? [[String: Any]] ?? []).compactMap { s in
            (s["uuid"] as? String).map { Space(uuid: $0, normal: (s["type"] as? Int ?? 0) == 0) } } }
    }

    // The id of the desktop showing now: cheap enough to ask many times a second.
    static var activeID: UInt64 { CGSGetActiveSpace(CGSMainConnectionID()) }

    // The desktop showing on one screen. With a desktop per screen, a swipe on another screen changes the active
    // desktop but not this one. Nil when it can't be told.
    // Each screen's desktop now, by the screen's identifier ("Main" when all screens share one list).
    static func spaces() -> [String: UInt64] { spaces(in: CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? []) }
    static func spaces(in displays: [[String: Any]]) -> [String: UInt64] {
        var out: [String: UInt64] = [:]
        for d in displays {
            if let name = (d["Display Identifier"] as? String)?.uppercased(), let id = ((d["Current Space"] as? [String: Any])?["id64"] as? NSNumber)?.uint64Value { out[name] = id }
        }
        return out
    }
    static func name(of screen: NSScreen?) -> String? {
        guard let number = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else { return nil }
        return (CFUUIDCreateString(nil, uuid) as String).uppercased()
    }
    // Whether the desktop on this screen changed between two readings; nil when it can't be told. Every screen is kept
    // in each reading, so it holds after the mascot moves to another screen. One list for all screens counts for any.
    // Which way the user went: 1 to a desktop further right in the screen's row, -1 further left; nil when it can't be told.
    static func step(from before: [String: UInt64], to after: [String: UInt64], on display: String?) -> Int? {
        step(from: before, to: after, on: display, in: CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? [])
    }
    static func step(from before: [String: UInt64], to after: [String: UInt64], on display: String?, in displays: [[String: Any]]) -> Int? {
        let one = before.count == 1 && after.count == 1
        guard let was = one ? before.values.first : display.flatMap({ before[$0] }), let now = one ? after.values.first : display.flatMap({ after[$0] }), was != now else { return nil }
        for d in displays {
            let ids = (d["Spaces"] as? [[String: Any]] ?? []).compactMap { ($0["id64"] as? NSNumber)?.uint64Value ?? ($0["ManagedSpaceID"] as? NSNumber)?.uint64Value }
            if let a = ids.firstIndex(of: was), let b = ids.firstIndex(of: now) { return b > a ? 1 : -1 }
        }
        return nil
    }
    static func changed(from before: [String: UInt64], to after: [String: UInt64], on display: String?) -> Bool? {
        if before.count == 1, after.count == 1 { return before.values.first != after.values.first }
        guard let display, let now = after[display], let was = before[display] else { return nil }
        return now != was
    }

    // The desktop showing now, or nil when it can't be told.
    static var active: Space? {
        let id = CGSGetActiveSpace(CGSMainConnectionID())
        let displays = CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? []
        for s in displays.flatMap({ $0["Spaces"] as? [[String: Any]] ?? [] }) where (s["ManagedSpaceID"] as? UInt64 ?? (s["ManagedSpaceID"] as? NSNumber)?.uint64Value) == id {
            if let uuid = s["uuid"] as? String { return Space(uuid: uuid, normal: (s["type"] as? Int ?? 0) == 0) }
        }
        return nil
    }

    // The desktop each screen shows now.
    static var showing: [Space] { Array(onScreens.values) }
    // By the screen's identifier ("MAIN" when all screens share one list).
    static var onScreens: [String: Space] {
        var out: [String: Space] = [:]
        for d in CGSCopyManagedDisplaySpaces(CGSMainConnectionID()) as? [[String: Any]] ?? [] {
            guard let name = (d["Display Identifier"] as? String)?.uppercased(), let now = d["Current Space"] as? [String: Any], let uuid = now["uuid"] as? String else { continue }
            out[name] = Space(uuid: uuid, normal: (now["type"] as? Int ?? 0) == 0)
        }
        return out
    }
    static func on(_ screen: NSScreen?, among all: [String: Space]) -> Space? { all[name(of: screen) ?? ""] ?? all["MAIN"] }

    // May the board be drawn now? Only on a normal desktop, and on its own one while that still exists: with a desktop
    // per screen, whichever screen shows it, not only the one the user works on ("active").
    static func boardMayAppear(saved: String?, active: Space?, showing: [Space] = [], all: [Space]) -> Bool {
        if let saved, showing.contains(where: { $0.uuid == saved && $0.normal }) { return true }
        guard let active else { return true }               // can't tell: draw where we are
        guard active.normal else { return false }           // never in a full-screen app's space
        guard let saved, all.contains(where: { $0.uuid == saved && $0.normal }) else { return true }
        return active.uuid == saved
    }
}

@MainActor final class BoardWall {
    static let paper = CGSize(width: 160, height: 150), window = CGSize(width: 190, height: 180)
    static var shown: Bool { (UserDefaults.standard.object(forKey: "boardShown") as? Bool ?? true) && !presenting }
    static var presenting = false      // hidden while the user presents (Model.presenting)
    // On the desktop: above the wallpaper and its icons, behind every window.
    static let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    private var notes: [String: (panel: NSPanel, card: BoardCard)] = [:]
    private(set) var cards: [BoardCard] = []         // everything on the board, drawn or not
    var faded: (BoardCard) -> Bool = { _ in false }  // resolved over a week ago: shown paler
    var onImportance: (String, String) -> Void = { _, _ in }    // a note dragged to another height: id, importance
    private var settle: [String: Timer] = [:]
    private var placing = false                       // the app is moving a note itself, not the user
    private var displaysChanged = Date.distantPast
    var places: [String: [Double]] = [:]                    // id -> x, y of the window, once dragged or placed (not private: tests)
    private var lastRead = Date.distantPast, today = ""
    var hasRead: Bool { lastRead != .distantPast }      // the board file has been read at least once
    var wasShown = false
    private var held = false                          // some notes wait for a full-screen app to leave their screen
    private var timer: Timer?
    private let placesFile = Setup.profile.file("board-places.json")

    // The board's note: the notes folder and the board's path in it (Setup.swift).
    static var file: URL? { Setup.boardFile }

    // The desktop the board lives on, by its id, kept across restarts.
    private var home: String? {
        get { UserDefaults.standard.string(forKey: "boardSpace") }
        set { if !Model.underTest { UserDefaults.standard.set(newValue, forKey: "boardSpace") } }
    }
    private var onHome: Bool { onHomeNow?() ?? Desktops.boardMayAppear(saved: home, active: Desktops.active, showing: Desktops.showing, all: Desktops.all) }
    private var homeExists: Bool { home.map { saved in Desktops.all.contains { $0.uuid == saved && $0.normal } } ?? false }
    // Why the stickers can't be seen on the screen now, for what Buddy says of them; nil: they can.
    var unseen: String? {
        if Self.presenting { return "off the screen while it is shared; they come back by themselves after" }
        if !Self.shown { return "not shown: switched off in Settings" }
        return onHome ? nil : "on another desktop than the ones showing now"
    }
    var onHomeNow: (() -> Bool)?        // tests: the desktop showing may be anyone's (a full-screen app's)

    func start() {
        NotificationCenter.default.addObserver(forName: .boardHere, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.moveHere() } }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.displaysChanged = Date() } }
        // Arriving on the board's desktop: notes that couldn't be drawn elsewhere are made here.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.wasShown = false; self?.refresh() }
        }
        if let data = try? Data(contentsOf: placesFile), let saved = try? JSONSerialization.jsonObject(with: data) as? [String: [Double]] { places = saved }
        refresh()
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        RunLoop.main.add(t, forMode: .common); timer = t
    }

    // Reads the note when it has changed (or the day has), and brings the notes on the desktop in line.
    // The cards are read also while the board is hidden: the reminders still need them.
    func hideForSharing() {
        for (_, note) in notes { note.panel.orderOut(nil) }
        for panel in leaving.values { panel.orderOut(nil) }
        wasShown = false
    }

    func refresh(now: Date = Date()) {
        let day = ISO8601DateFormatter.day.string(from: now)
        guard let file = Self.file else { if wasShown { show([], today: day, prune: false) }; wasShown = false; cards = []; return }
        // Missing or unreadable for a moment (Obsidian Sync writing it, a rename): what was read last
        // stays, with its places, ages and snoozes, and it is tried again on the next look.
        guard let changed = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date else { return }
        let fresh = changed != lastRead
        if fresh {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { return }
            lastRead = changed; cards = BoardCard.parse(text)
        }
        guard Self.shown else { if wasShown || !notes.isEmpty && !Self.presenting { show([], today: day, prune: false) }; wasShown = false; return }
        guard fresh || day != today || !wasShown || held else { return }
        // Away from its desktop nothing can be put back: it counts as shown only once it is, and is tried again until then.
        let here = onHome
        guard fresh || day != today || here else { return }
        wasShown = here
        show(cards, today: day)
    }

    // Where a sticker is now, for an act there (Errands.swift: a board tool says so; a change made in
    // Obsidian is not acted out): its note's frame, or where it was when it was taken off the board; nil when the
    // board is not shown on this desktop, or the spot is covered or off the screens.
    private var gone: [String: NSRect] = [:]
    // A tool's change is acted out: the creature carries a new sticker in, writes a changed one (carrying
    // it first when it moved to another column) and carries a removed one away. So for a moment after a change the board
    // keeps what it was: a removed note's window stays up (`leaving`), and a changed one's place and picture before
    // (`before`); the act claims them, and what no act claims (a change made in Obsidian) just shows.
    struct Change { let panel: NSPanel; let from: NSRect?; let to: NSRect?; let before: NSView?; let after: NSView? }
    private var leaving: [String: NSPanel] = [:]
    private var before: [String: (from: NSRect?, picture: NSView?, at: Date)] = [:]
    // Notes being carried or written, by their errands' tokens: their moves are not the user's, and the note is the
    // board's again once the last errand on it lets go (one may wait in line behind another on the same note).
    private(set) var carried: [String: Set<Int>] = [:]
    private var tokens = 0
    static let claimFor = 2.0                        // seconds a change waits for its act
    var inView: (NSRect) -> Bool = { BoardWall.inView($0) }      // the spot not covered (tests: the screen may be anyone's)
    // A sticker's act needs only its spot on a screen: covered by another app's window, the creature still goes there and
    // lifts the note above the windows for the act (a covered check left notes changing alone).
    var onScreen: (NSRect) -> Bool = { r in NSScreen.screens.contains { $0.frame.intersects(r) } }
    // The stickers in view now, for what it perceives of its own things (Desktop.swift).
    var shownFrames: [NSRect] {
        guard Self.shown, onHome, wasShown else { return [] }
        return notes.values.map(\.panel.frame).filter(inView)
    }
    // A change a tool just made, for its act: the note's window, where it was and is to be, and its pictures before
    // and after. Nil when the board isn't shown here, the spot is covered or off the screens, or nothing changed just now.
    func claim(_ id: String, now: Date = Date()) -> Change? {
        guard Self.shown, onHome, wasShown else { return nil }
        if let panel = leaving.removeValue(forKey: id) {
            guard onScreen(gone[id] ?? panel.frame) else { if carried[id] == nil { panel.orderOut(nil) }; return nil }
            let from = gone.removeValue(forKey: id) ?? panel.frame        // its place, also when it is in hand just now
            return Change(panel: panel, from: from, to: nil, before: nil, after: nil)
        }
        guard let note = notes[id], let was = before.removeValue(forKey: id), now.timeIntervalSince(was.at) < Self.claimFor else { return nil }
        let to = places[id].map(Self.rect) ?? note.panel.frame
        guard onScreen(to) || was.from.map(onScreen) == true else { return nil }
        // A new note: the same paper, blank, until it is written on. One still in hand from another errand isn't drawn yet.
        return Change(panel: note.panel, from: was.from, to: to, before: was.picture ?? Self.picture(of: note.card.blank, today: today, faded: faded(note.card)),
                      after: carried[id] == nil ? note.panel.contentView : Self.picture(of: note.card, today: today, faded: faded(note.card)))
    }
    static func rect(_ at: [Double]) -> NSRect { NSRect(x: at[0], y: at[1], width: window.width, height: window.height) }
    // The creature has a note in hand, or is writing it (StickerCarry). Released, it is the board's again: as the board has
    // it now, where the board has it; one no longer on the board goes.
    func carry(_ id: String) -> Int { tokens += 1; carried[id, default: []].insert(tokens); return tokens }
    func release(_ id: String, token: Int, panel: NSPanel) {
        guard carried[id]?.remove(token) != nil, carried[id]?.isEmpty == true else { return }      // another errand still has it
        carried[id] = nil
        guard let note = notes[id], let at = places[id] else { panel.orderOut(nil); return }
        if note.panel !== panel { panel.orderOut(nil) }      // the board made its window again meanwhile
        // Drawn again whatever it showed, and put in its place, ending any move still under way.
        let p = note.panel, frame = Self.rect(at)
        p.contentView = Self.picture(of: note.card, today: today, faded: faded(note.card))
        p.alphaValue = 1; p.level = Self.level
        placing = true
        NSAnimationContext.runAnimationGroup { $0.duration = 0; p.animator().setFrame(frame, display: true) }
        p.setFrame(frame, display: true); placing = false
        if Self.shown { p.orderFront(nil) }
    }
    func frame(of id: String) -> NSRect? {
        let f = notes[id]?.panel.frame ?? gone.removeValue(forKey: id)
        guard Self.shown, onHome, wasShown else { return nil }
        return f.flatMap { onScreen($0) ? $0 : nil }
    }

    // "prune": forget the places of cards no longer on the board; not when the board is only hidden.
    func show(_ cards: [BoardCard], today day: String, prune: Bool = true) {
        let ids = Set(cards.map(\.id))
        // New notes go to the screen that shows the board's desktop; the user may be working on another one.
        let desks = Model.underTest ? [:] : Desktops.onScreens, homeNow = home
        let screen = (NSScreen.screens.first { homeNow != nil && Desktops.on($0, among: desks)?.uuid == homeNow } ?? NSScreen.main)?.visibleFrame ?? .zero
        // A window made or shown again joins what its screen shows now: never a full-screen app's space.
        func free(_ r: NSRect) -> Bool { Desktops.on(NSScreen.screens.first { $0.frame.contains(NSPoint(x: r.midX, y: r.midY)) }, among: desks)?.normal ?? true }
        held = false
        before = before.filter { Date().timeIntervalSince($0.value.at) < Self.claimFor }
        // A new note's window joins the desktop showing when it is made: only on the board's own.
        let here = onHome
        if here, home == nil || notes.isEmpty && !homeExists, let active = Desktops.active, active.normal { home = active.uuid }
        // Taken off the board (not only hidden with it): where it was is kept, for an act there.
        if gone.count > 20 { gone = [:] }
        let titles = Set(cards.map(\.title))
        for (id, note) in notes where !ids.contains(id) {
            notes[id] = nil
            if prune, !titles.contains(note.card.title) {      // (the same sticker under a new id just goes)
                gone[id] = carried[id] != nil ? places[id].map(Self.rect) ?? note.panel.frame : note.panel.frame      // not where a hand holds it
                // It stays up a moment, for an act to carry it away; then it goes.
                leaving[id]?.orderOut(nil); leaving[id] = note.panel
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.claimFor) { [weak self] in
                    guard let self, let p = self.leaving[id], p === note.panel else { return }
                    self.leaving[id] = nil; p.orderOut(nil)
                }
            } else { note.panel.orderOut(nil) }
        }
        for card in cards {
            if let note = notes[card.id], note.card == card, day == today {
                // Taken off the screen while it was shared: back, on the board's own desktop.
                if here, Self.shown, carried[card.id] == nil, !note.panel.isVisible { if free(note.panel.frame) { note.panel.orderFront(nil) } else { held = true } }
                continue
            }
            if notes[card.id] == nil && !here { continue }
            if notes[card.id] == nil, let at = places[card.id], !free(Self.rect(at)) { held = true; continue }
            let old = notes[card.id]?.card
            let moved = old.map { $0.state != card.state } ?? false
            let raised = old.map { $0.importance != card.importance } ?? false
            let panel = notes[card.id]?.panel ?? makePanel(card.id)
            // As it was, for its act: its place by the board, and its picture (drawn again when a carried note's window shows something else).
            if let old { before[card.id] = (places[card.id].map(Self.rect), carried[card.id] == nil ? panel.contentView : Self.picture(of: old, today: today, faded: faded(old)), Date()) }
            else { before[card.id] = (nil, nil, Date()) }
            // A place on no screen now (a display taken away) is given up, so the note shows in its state's area.
            if let at = places[card.id], !NSScreen.screens.contains(where: { $0.frame.intersects(NSRect(x: at[0], y: at[1], width: Self.window.width, height: Self.window.height)) }) { places[card.id] = nil }
            // A note that changed state moves to that state's area, as one would on a real board.
            if moved || places[card.id] == nil {
                let spot = card.spot(on: screen, size: Self.window)
                places[card.id] = [spot.x, spot.y]
            } else if raised, let at = places[card.id] {
                // More or less important: up or down on the display it is on, staying where it is across.
                let own = Self.display(of: at, among: NSScreen.screens.map { ($0.frame, $0.visibleFrame) }) ?? screen
                if BoardCard.importance(atMiddle: at[1] + Self.window.height / 2, on: own) != card.importance {
                    places[card.id] = [at[0], BoardCard.height(card.importance, on: own, size: Self.window, at: Double(card.seed % 1000) / 1000)]
                }
            }
            let at = places[card.id]!
            let frame = NSRect(x: at[0], y: at[1], width: Self.window.width, height: Self.window.height)
            notes[card.id] = (panel, card)
            if carried[card.id] != nil { continue }           // in the creature's hands: it shows so once put down (release)
            panel.contentView = Self.picture(of: card, today: day, faded: faded(card))
            placing = true; panel.setFrame(frame, display: true); placing = false
            if Self.shown { panel.orderFront(nil) }
        }
        today = day
        if prune { for id in places.keys where !ids.contains(id) { places[id] = nil } }
        savePlaces()
    }

    // The usable part of the display a sticker's middle is on.
    static func display(of at: [Double], among displays: [(frame: NSRect, usable: NSRect)]) -> NSRect? {
        let r = rect(at), middle = NSPoint(x: r.midX, y: r.midY)
        return (displays.first { $0.frame.contains(middle) } ?? displays.first { $0.frame.intersects(r) })?.usable
    }

    // Is this part of the desktop in view: the board's desktop showing, and no other app's window over it?
    static func inView(_ frame: NSRect) -> Bool {
        guard let main = NSScreen.screens.first?.frame else { return false }
        let mine = ProcessInfo.processInfo.processIdentifier
        let windows = WindowList.rows()
        // Window bounds count from the top left of the main screen.
        let middle = CGPoint(x: frame.midX, y: main.maxY - frame.midY)
        return !windows.contains { w in
            guard (w[kCGWindowLayer as String] as? Int) == 0, (w[kCGWindowOwnerPID as String] as? Int32) != mine,
                  let b = w[kCGWindowBounds as String] as? [String: Double] else { return false }
            return CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0).contains(middle)
        }
    }

    private func makePanel(_ id: String) -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = Self.level
        p.collectionBehavior = [.stationary, .ignoresCycle]      // one desktop; stays put for Show Desktop
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.hidesOnDeactivate = false
        p.isMovableByWindowBackground = true
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: p, queue: .main) { [weak self, weak p] _ in
            MainActor.assumeIsolated {
                // A delayed move from a removed or replaced panel is not a drag.
                guard let self, let p, self.notes[id]?.panel === p, self.carried[id] == nil else { return }
                self.places[id] = [p.frame.minX, p.frame.minY]
                // Dragged higher or lower: once it has settled, its place is saved and its importance follows.
                guard !self.placing else { return }
                self.settle[id]?.invalidate()
                self.settle[id] = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.savePlaces(); self?.settled(id) } }
            }
        }
        return p
    }

    private func settled(_ id: String) {
        settle[id] = nil
        // A display came or went: macOS moved the window, not the user.
        guard Date().timeIntervalSince(displaysChanged) > 3 else { return }
        guard let note = notes[id], let screen = (note.panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        let now = BoardCard.importance(atMiddle: note.panel.frame.midY, on: screen)
        guard now != note.card.importance else { return }
        var card = note.card; card.importance = now
        notes[id] = (note.panel, card)          // so the next reading doesn't move it back
        onImportance(id, now)
    }

    private func savePlaces() {
        guard !Model.underTest, let data = try? JSONSerialization.data(withJSONObject: places) else { return }
        Store.write(data, to: placesFile)
    }

    // A note drawn once, as a still picture the window shows: for an ordinary screen and for a Retina one, and macOS takes
    // the one its window's screen needs. The user may be working on the other screen, or drag it there.
    static func picture(of card: BoardCard, today: String, faded: Bool = false) -> NSView {
        let r = ImageRenderer(content: StickyNote(card: card, today: today).opacity(faded ? 0.5 : 1))
        r.scale = 1; let plain = r.cgImage
        r.scale = 2; let fine = r.cgImage
        guard let plain, let fine else { return NSHostingView(rootView: StickyNote(card: card, today: today)) }
        let size = NSSize(width: plain.width, height: plain.height), image = NSImage(size: size)
        for one in [plain, fine] { let rep = NSBitmapImageRep(cgImage: one); rep.size = size; image.addRepresentation(rep) }
        let view = DraggablePicture(image: image); view.imageScaling = .scaleAxesIndependently
        return view
    }

    // The board moves to the desktop that is showing now: each note's window is made again here.
    func moveHere() {
        guard let active = Desktops.active, active.normal else { return }       // not to a full-screen app
        home = active.uuid
        for (_, note) in notes { note.panel.orderOut(nil); note.panel.close() }
        notes = [:]; wasShown = false
        refresh()
    }

    var count: Int { notes.count }
}
