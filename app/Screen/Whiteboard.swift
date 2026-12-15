// The whole screen as the assistant's whiteboard: lines, arrows, circles, boxes, crosses, underlines, free-hand
// paths and short labels, filled or not, drawn over everything, to explain or to draw a picture. The creature runs over, and
// the marks begin once it is there; it wipes them off the same way (Errands.swift). Marks are data from the draw_marks tool, checked here; the layer never
// takes a click, shows in screen sharing, and goes with Esc, after a
// few minutes, or when another app comes to the front.
import AppKit
import ScreenCaptureKit
import SwiftUI

// One mark. Points are fractions of the display, 0 to 1, from its top left, so size and resolution don't matter.
struct Mark: Equatable {
    enum Kind: String, CaseIterable { case line, arrow, circle, box, cross, underline, label, path }
    var kind: Kind
    var points: [CGPoint]
    var colour = "#e5484d"
    var text = ""
    var dashed = false
    var fill: String?                      // a box, circle or path painted inside

    // Borders: marks in one call, kept on the screen (the oldest go first), points of a free-hand path, of other marks.
    static let most = 60, kept = 200, longestText = 40, pathPoints = 64, markPoints = 4
    var closed: Bool { kind == .path && points.count >= 3 && hypot(points[0].x - points[points.count - 1].x, points[0].y - points[points.count - 1].y) < 0.02 }

    // From the tool's input; nil when it isn't a mark. Points are held to the screen, text cut.
    static func read(_ any: Any?) -> Mark? {
        guard let d = any as? [String: Any], let kind = Kind(rawValue: (d["kind"] as? String ?? "").lowercased()),
              let raw = d["points"] as? [Any] else { return nil }
        let limit = kind == .path ? pathPoints : markPoints
        let points = raw.prefix(limit).compactMap { p -> CGPoint? in
            guard let xy = p as? [Any], xy.count == 2, let x = (xy[0] as? NSNumber)?.doubleValue, let y = (xy[1] as? NSNumber)?.doubleValue, x.isFinite, y.isFinite else { return nil }
            return CGPoint(x: max(0, min(1, x)), y: max(0, min(1, y)))
        }
        guard !points.isEmpty, points.count == min(raw.count, limit) else { return nil }
        var mark = Mark(kind: kind, points: points)
        if let c = d["colour"] as? String ?? d["color"] as? String, c.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil { mark.colour = c.lowercased() }
        mark.text = String((d["text"] as? String ?? "").replacingOccurrences(of: "\n", with: " ").prefix(longestText))
        mark.dashed = d["dashed"] as? Bool ?? false
        if [.box, .circle, .path].contains(kind), let f = d["fill"] as? String, f.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil { mark.fill = f.lowercased() }
        if kind == .label && mark.text.trimmingCharacters(in: .whitespaces).isEmpty { return nil }
        if [.line, .arrow, .underline, .box, .path].contains(kind) && points.count < 2 { return nil }
        return mark
    }
    static func list(_ any: Any?) -> [Mark] { Array(((any as? [Any]) ?? []).compactMap(read).prefix(most)) }

    // A circle around a thing on the screen (AppKit coordinates), with a little room.
    static func around(_ frame: CGRect, on display: CGRect, room: CGFloat = 10) -> Mark {
        let f = frame.insetBy(dx: -room, dy: -room)
        let a = CGPoint(x: (f.minX - display.minX) / display.width, y: (display.maxY - f.maxY) / display.height)
        let b = CGPoint(x: (f.maxX - display.minX) / display.width, y: (display.maxY - f.minY) / display.height)
        let clamp = { (p: CGPoint) in CGPoint(x: max(0, min(1, p.x)), y: max(0, min(1, p.y))) }
        return Mark(kind: .circle, points: [clamp(a), clamp(b)])
    }

    // How long it takes to draw.
    var drawing: Double { kind == .label ? min(1, 0.15 + Double(text.count) * 0.03) : kind == .cross ? 0.4 : kind == .path ? min(1.5, 0.3 + Double(points.count) * 0.02) : 0.5 }

    // Where the pen starts and ends, as fractions.
    var start: CGPoint { kind == .circle && points.count == 1 ? CGPoint(x: points[0].x, y: max(0, points[0].y - 0.05)) : points[0] }
    var end: CGPoint { [.line, .arrow, .underline, .path].contains(kind) ? points[points.count - 1] : start }
}

@MainActor final class Whiteboard: ObservableObject {
    // since: when its drawing began (nil: not yet); gone: when the creature began wiping it off (nil: not yet).
    struct Drawn: Equatable { var mark: Mark; var since: Date?; var gone: Date? = nil; var id = 0 }
    @Published private(set) var marks: [Drawn] = []
    private var nextID = 0
    // Wiped off by the creature's hands (what it changes it touches): they fade this long.
    static let wipeTime = 0.6
    private(set) var screen: NSRect = .zero        // the display drawn on
    private(set) var frontApp: String?             // the app in front when drawing began
    private var panel: NSPanel?
    private var keys: [Any] = []

    var isEmpty: Bool { marks.isEmpty }
    // The marks still there, not being wiped off.
    var showing: [Drawn] { marks.filter { $0.gone == nil } }
    var growing: Bool { marks.contains { d in d.since.map { Date().timeIntervalSince($0) < d.mark.drawing } ?? false || d.gone.map { Date().timeIntervalSince($0) < Self.wipeTime } ?? false } }

    // New marks, not drawn yet: each starts when begin(_:) is called for it.
    // Returns how many of the oldest went to make room.
    @discardableResult func add(_ new: [Mark], on display: NSRect, front: String?, now: Date = Date()) -> Int {
        if marks.isEmpty || display != screen { marks = []; screen = display; frontApp = Self.other(front) }
        let all = marks + new.map { m -> Drawn in nextID += 1; return Drawn(mark: m, since: nil, id: nextID) }
        marks = Array(all.suffix(Mark.kept))
        show()
        return all.count - marks.count
    }
    // The creature is there: these marks fade under its hands, and are gone once faded (the layer too, when none is left).
    func wipe(_ ids: Set<Int>, now: Date = Date()) {
        var any = false
        for i in marks.indices where ids.contains(marks[i].id) && marks[i].gone == nil { marks[i].gone = now; any = true }
        guard any else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.wipeTime + 0.05) { [weak self] in self?.sweep() }
    }
    func sweep(now: Date = Date()) {
        marks.removeAll { $0.gone.map { now.timeIntervalSince($0) >= Self.wipeTime } ?? false }
        if marks.isEmpty { clear() }
    }
    func begin(id: Int, now: Date = Date()) { if let i = marks.firstIndex(where: { $0.id == id }) { begin(i, now: now) } }
    func begin(_ index: Int, now: Date = Date()) {
        guard marks.indices.contains(index), marks[index].since == nil else { return }
        marks[index].since = now
        // One more change when it is drawn, so the view stops animating.
        let done = marks[index].mark.drawing + 0.05
        DispatchQueue.main.asyncAfter(deadline: .now() + done) { [weak self] in self?.objectWillChange.send() }
    }
    // Where the creature stands so its pencil's point (Mascot's .penning pose, from its bottom centre) is on this
    // point of a mark, kept on the screen.
    static let pen = NSPoint(x: 76, y: 70)
    func standing(_ p: CGPoint) -> NSPoint {
        let s = (NSScreen.screens.first { $0.frame == screen } ?? NSScreen.main)?.visibleFrame ?? screen
        let tip = onScreen(p)
        return NSPoint(x: max(s.minX + 90, min(s.maxX - 90, tip.x - Self.pen.x)), y: max(s.minY, min(s.maxY - 180, tip.y - Self.pen.y)))
    }
    func clear() {
        marks = []; frontApp = nil; following = nil
        panel?.orderOut(nil); panel = nil
        for k in keys { NSEvent.removeMonitor(k) }
        keys = []
    }
    // Called from the model's tick: gone when another app comes to the front. No timer: they stay until
    // the user says to clear them (clear_marks), presses Esc or moves on.
    // The assistant's own typing window in front counts as no app: the marks belong to the one under it.
    func tick(now: Date, front: String?) {
        guard !marks.isEmpty else { return }
        let app = Self.other(front)
        if frontApp == nil { frontApp = app }
        if app != nil && app != frontApp { clear(); return }
        if following != nil, now.timeIntervalSince(lastFollowed) >= 1, !checking { lastFollowed = now; checkWindow() }
    }

    // Marks from a look belong to the window looked at: they move with it, and go when it closes or what
    // it shows changes (a scroll, another page). Its look is a tiny grey picture of that window alone.
    private var following: (id: CGWindowID, bounds: CGRect, print: [UInt8]?)?
    private var lastFollowed = Date.distantPast, checking = false
    var isFollowing: Bool { following != nil }              // for tests
    var windowBounds: (CGWindowID) -> CGRect? = { id in
        (CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]])?.first.flatMap { info in
            (info[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
    }
    var windowPrint: (CGWindowID) async -> [UInt8]? = { id in await Whiteboard.fingerprint(id) }
    func follow(_ window: CGWindowID?) {
        guard let window, let bounds = windowBounds(window) else { following = nil; return }
        following = (window, bounds, nil)
        checking = true
        Task { let print = await windowPrint(window); if following?.id == window { following?.print = print }; checking = false }
    }
    func checkWindow() {
        guard let f = following else { return }
        guard let now = windowBounds(f.id), now.width > 0 else { clear(); return }        // closed
        if now.origin != f.bounds.origin, screen.width > 0 {                                // moved: the marks go with it
            let dx = (now.minX - f.bounds.minX) / screen.width, dy = (now.minY - f.bounds.minY) / screen.height
            for i in marks.indices { marks[i].mark.points = marks[i].mark.points.map { CGPoint(x: $0.x + dx, y: $0.y + dy) } }
            following?.bounds = now
        }
        guard let before = f.print else { return }
        checking = true
        Task {
            let after = await windowPrint(f.id)
            checking = false
            guard following?.id == f.id, let after, after.count == before.count else { return }
            let change = zip(before, after).map { abs(Int($0) - Int($1)) }.reduce(0, +) / max(1, after.count)
            if change > 10 { clear() }                                                      // it shows something else now
        }
    }
    nonisolated static func fingerprint(_ id: CGWindowID) async -> [UInt8]? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true),
              let window = content.windows.first(where: { $0.windowID == id }) else { return nil }
        let setup = SCStreamConfiguration(); setup.width = 32; setup.height = 24; setup.showsCursor = false
        guard let image = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: setup) else { return nil }
        return ScreenLook.grey(image, origin: .zero, width: 32, height: 24)?.pixels
    }
    private static func other(_ app: String?) -> String? { app == Bundle.main.bundleIdentifier ? nil : app }

    var makesPanel = !Model.underTest              // tests that need the real layer turn it on
    private func show() {
        if panel == nil && makesPanel {
            let p = NSPanel(contentRect: screen, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .floating                                 // above windows, below the mascot (.statusBar)
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.hidesOnDeactivate = false
            p.ignoresMouseEvents = true                         // always: it never takes a click
            p.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: WhiteboardView(board: self))
            host.sizingOptions = []
            p.contentView = host
            panel = p
            // Esc clears it, wherever the keyboard is.
            let esc: (NSEvent) -> Void = { [weak self] e in if e.keyCode == 53 { MainActor.assumeIsolated { self?.clear() } } }
            if let g = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: esc) { keys.append(g) }
            if let l = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { esc($0); return $0 }) { keys.append(l) }
        }
        panel?.setFrame(screen, display: true)
        panel?.orderFrontRegardless()
    }
    var panelIgnoresClicks: Bool? { panel?.ignoresMouseEvents }       // for tests
    var hasPanel: Bool { panel != nil }

    // A point given as fractions, on the screen in AppKit's coordinates (origin bottom left).
    func onScreen(_ p: CGPoint) -> NSPoint { NSPoint(x: screen.minX + p.x * screen.width, y: screen.maxY - p.y * screen.height) }
}

// The marks, each drawn stroke by stroke over its drawing time. It only animates while one is growing.
struct WhiteboardView: View {
    @ObservedObject var board: Whiteboard
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !board.growing)) { t in
            Canvas { g, size in Self.draw(board.marks, in: &g, size: size, now: t.date) }
        }
        .ignoresSafeArea()
    }

    static func colour(_ hex: String) -> Color { Film.colour(hex) ?? .red }

    static func draw(_ marks: [Whiteboard.Drawn], in g: inout GraphicsContext, size: CGSize, now: Date) {
        for d in marks {
            guard let since = d.since else { continue }
            g.opacity = d.gone.map { max(0, 1 - now.timeIntervalSince($0) / Whiteboard.wipeTime) } ?? 1
            let m = d.mark, part = max(0, min(1, now.timeIntervalSince(since) / m.drawing))
            let at = { (p: CGPoint) in CGPoint(x: p.x * size.width, y: p.y * size.height) }
            let pts = m.points.map(at), c = colour(m.colour)
            let style = StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round, dash: m.dashed ? [12, 9] : [])
            var path = Path()
            switch m.kind {
            case .line, .arrow:
                path.addLines(pts)
            case .path:
                path.addLines(pts); if m.closed { path.closeSubpath() }
            case .underline:
                let y = pts.map(\.y).max()! + 4
                path.move(to: CGPoint(x: pts.map(\.x).min()!, y: y)); path.addLine(to: CGPoint(x: pts.map(\.x).max()!, y: y))
            case .circle:
                let r = pts.count == 1 ? CGRect(x: pts[0].x - 0.05 * size.width, y: pts[0].y - 0.05 * size.width, width: 0.1 * size.width, height: 0.1 * size.width)
                    : CGRect(x: pts.map(\.x).min()!, y: pts.map(\.y).min()!, width: max(8, pts.map(\.x).max()! - pts.map(\.x).min()!), height: max(8, pts.map(\.y).max()! - pts.map(\.y).min()!))
                let mid = CGPoint(x: r.midX, y: r.midY)
                path.addArc(center: .zero, radius: 1, startAngle: .degrees(-90), endAngle: .degrees(270), clockwise: false)
                path = path.applying(CGAffineTransform(translationX: mid.x, y: mid.y).scaledBy(x: r.width / 2, y: r.height / 2))
            case .box:
                let r = CGRect(x: pts.map(\.x).min()!, y: pts.map(\.y).min()!, width: pts.map(\.x).max()! - pts.map(\.x).min()!, height: pts.map(\.y).max()! - pts.map(\.y).min()!)
                path.addRect(r)
            case .cross:
                let s = 0.015 * size.width, p = pts[0]
                path.move(to: CGPoint(x: p.x - s, y: p.y - s)); path.addLine(to: CGPoint(x: p.x + s, y: p.y + s))
                path.move(to: CGPoint(x: p.x + s, y: p.y - s)); path.addLine(to: CGPoint(x: p.x - s, y: p.y + s))
            case .label:
                let shown = String(m.text.prefix(Int((Double(m.text.count) * part).rounded(.up))))
                let text = Text(shown).font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(c)
                let resolved = g.resolve(text), box = resolved.measure(in: size)
                let origin = CGPoint(x: min(pts[0].x, size.width - box.width - 8), y: min(pts[0].y, size.height - box.height - 6))
                g.fill(Path(roundedRect: CGRect(x: origin.x - 6, y: origin.y - 3, width: box.width + 12, height: box.height + 6), cornerRadius: 6), with: .color(.white.opacity(0.85)))
                g.draw(resolved, at: origin, anchor: .topLeading)
                continue
            }
            if let fill = m.fill, part >= 1 { g.fill(path, with: .color(colour(fill))) }      // painted once its outline is there
            g.stroke(path.trimmedPath(from: 0, to: part), with: .color(c), style: style)
            if m.kind == .arrow, part >= 1, pts.count >= 2 {             // its head, once the shaft is there
                let a = pts[pts.count - 2], b = pts[pts.count - 1], angle = atan2(b.y - a.y, b.x - a.x), l = 18.0
                var head = Path()
                head.move(to: CGPoint(x: b.x - l * cos(angle - 0.45), y: b.y - l * sin(angle - 0.45))); head.addLine(to: b)
                head.addLine(to: CGPoint(x: b.x - l * cos(angle + 0.45), y: b.y - l * sin(angle + 0.45)))
                g.stroke(head, with: .color(c), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
