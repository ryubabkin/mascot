// The whole screen as the assistant's whiteboard: lines, arrows, circles, boxes, crosses, underlines, free-hand
// paths and short labels, filled or not, drawn over everything, to explain or to draw a picture. The creature runs over, and
// the marks begin once it is there; it wipes them off the same way (Errands.swift). Marks are data from the draw_marks tool, checked here; the layer never
// takes a click and hides while the screen is shared. Marks stay, on every display they were drawn on, until it
// wipes them (a circle round a thing found is a pointer and fades by itself: Model.pointerCircles).
import AppKit
import SwiftUI

@MainActor extension Model {
    // "screens": the screens themselves changed (size, place, one gone), so nothing stands where it stood.
    func desktopChanged(screens: Bool = false) {
        slides?.pause(clear: true)
        desktopRevision += 1
        // Each screen has its own desktops: one switched beside it touches neither its walk nor its ink nor a look there.
        let now = whiteboard.spaceMap(), changed = screens ? nil : Whiteboard.switched(from: spacesSeen, to: now)
        spacesSeen = now
        if let changed, let used = bodyDisplays(), used.isDisjoint(with: changed) {} else { bodyRevision += 1 }
        let stands = { [whiteboard] (look: Look?) -> Bool in
            guard let changed, let look, let id = whiteboard.displays().first(where: { $0.frame == look.display })?.id else { return false }
            return !changed.contains(id)
        }
        if !stands(lookShown) { lookShown = nil }
        if !stands(pendingLook) { pendingLook = nil }
        whiteboard.desktopChanged(on: changed)
    }
}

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

    // Both the canvas and the desktop pencil use this exact geometry in display points.
    func stroke(in size: CGSize) -> Path {
        let m = self
        let pts = points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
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
        case .label: break
        }
        return path
    }

    // Pace the pencil by distance on this display. Dense paths and large circles
    // need more time than a short underline.
    func traceTime(in size: CGSize) -> Double {
        guard kind != .label else { return drawing }
        let path = stroke(in: size)
        var last = contact(in: size, progress: 0), distance = 0.0
        for i in 1...24 {
            if let point = path.trimmedPath(from: 0, to: Double(i) / 24).currentPoint {
                distance += hypot(point.x - last.x, point.y - last.y)
                last = point
            }
        }
        return min(4, max(0.65, distance / 800))
    }

    // The label stays put while the pencil reveals its full typeset line.
    func labelBox(in size: CGSize) -> CGRect {
        let measured = (text as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 20, weight: .heavy)])
        let width = min(max(0, size.width - 16), ceil(measured.width)), height = ceil(measured.height)
        return CGRect(x: max(8, min(points[0].x * size.width, size.width - width - 8)),
                      y: max(6, min(points[0].y * size.height, size.height - height - 6)), width: width, height: height)
    }

    func contact(in size: CGSize, progress: Double) -> CGPoint {
        if kind == .label {
            let box = labelBox(in: size)
            return CGPoint(x: box.minX + box.width * progress, y: box.midY)
        }
        let path = stroke(in: size)
        if progress > 0, let point = path.trimmedPath(from: 0, to: progress).currentPoint { return point }
        var start: CGPoint?
        path.forEach { element in
            if start == nil, case .move(let point) = element { start = point }
        }
        return start ?? CGPoint(x: points[0].x * size.width, y: points[0].y * size.height)
    }

    // Where the pen starts and ends, as fractions.
    var start: CGPoint { kind == .circle && points.count == 1 ? CGPoint(x: points[0].x, y: max(0, points[0].y - 0.05)) : points[0] }
    var end: CGPoint { [.line, .arrow, .underline, .path].contains(kind) ? points[points.count - 1] : start }
}

@MainActor final class Whiteboard: ObservableObject {
    // since: when its drawing began (nil: not yet); gone: when the creature began wiping it off (nil: not yet).
    struct Drawn: Equatable { var mark: Mark; var since: Date?; var progress: Double? = nil; var gone: Date? = nil; var id = 0; var display: NSRect = .zero; var displayID: UInt32? = nil; var space: UInt64? = nil
        // Some of its ink shows.
        var inked: Bool { gone == nil && (progress ?? (since == nil ? 0 : 1)) > 0 }
        func complete(at now: Date) -> Bool {
            guard gone == nil, let since else { return false }
            if let progress { return progress >= 1 }
            return now.timeIntervalSince(since) >= mark.drawing
        }
    }
    @Published private(set) var marks: [Drawn] = []
    private var nextID = 0
    // Wiped off by the creature's hands (what it changes it touches): they fade this long.
    static let wipeTime = 0.6
    private var latestDisplayID: UInt32?
    var displays: () -> [(id: UInt32, frame: NSRect)] = {
        Model.underTest ? [] : Whiteboard.actualDisplays()
    }
    private static func actualDisplays() -> [(id: UInt32, frame: NSRect)] {
        NSScreen.screens.compactMap { screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return (id.uint32Value, screen.frame)
        }
    }
    var spaceMap: () -> [UInt32: UInt64] = {
        if Model.underTest { return [:] }
        let spaces = Desktops.spaces()
        var result: [UInt32: UInt64] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
            result[id.uint32Value] = spaces[Desktops.name(of: screen) ?? ""] ?? spaces["MAIN"]
        }
        return result
    }
    @Published private var activeSpaces: [UInt32: UInt64] = [:]
    // Only marks created during this uninterrupted demo may be shown to viewers.
    private var demoStart: Int?
    func sharing(_ active: Bool, hidden: Bool) {
        let demo = active && !hidden
        if demo != (demoStart != nil) {
            demoStart = demo ? nextID : nil
            geometryRevision += 1
            detach()
        }
        setHidden(hidden)
    }
    func visible(_ mark: Drawn) -> Bool {
        if let demoStart, mark.id <= demoStart { return false }
        guard let id = mark.displayID else { return Model.underTest }
        guard let space = mark.space else { return Model.underTest }
        return activeSpaces[id] == space
    }
    private(set) var geometryRevision = 0
    // The screens whose desktop is another one now; nil when it can't be told.
    static func switched(from before: [UInt32: UInt64], to now: [UInt32: UInt64]) -> Set<UInt32>? {
        guard !before.isEmpty, !now.isEmpty else { return nil }
        return Set(before.keys).union(now.keys).filter { before[$0] == nil || before[$0] != now[$0] }
    }
    // "on": the screens switched (nil: unknown, so any). Ink on the others goes on growing.
    func desktopChanged(on changed: Set<UInt32>? = nil) {
        let touched = changed.map { ids in marks.contains { $0.displayID.map(ids.contains) ?? true } } ?? true
        if touched { geometryRevision += 1 }
        guard !marks.isEmpty else { return }
        if touched { detach() }
        activeSpaces = spaceMap()
        show()
    }
    private var originalScreen: NSRect = .zero
    var screen: NSRect { displays().first { $0.id == latestDisplayID }?.frame ?? originalScreen }        // the display drawn on
    private(set) var frontApp: String?             // the app in front when drawing began
    private var panels: [(id: UInt32, display: NSRect, window: NSPanel)] = []
    private(set) var hidden = false
    private var trackedMarks = Set<Int>()

    var isEmpty: Bool { marks.isEmpty }
    // The marks still there, not being wiped off.
    var showing: [Drawn] { marks.filter { $0.gone == nil && visible($0) } }
    @Published var tracingID: Int?
    var growing: Bool {
        let now = Date()
        return marks.contains { d in
            if let gone = d.gone { return now.timeIntervalSince(gone) < Self.wipeTime }
            if let progress = d.progress { return d.id == tracingID && progress < 1 }
            return d.since.map { now.timeIntervalSince($0) < d.mark.drawing } ?? false
        }
    }

    // New marks, not drawn yet: each starts when begin(_:) is called for it.
    // Returns the number of requested marks that did not fit.
    @discardableResult func add(_ new: [Mark], on display: NSRect, front: String?, now: Date = Date(), replacing: Set<Int> = []) -> Int {
        let retiring = marks.filter { $0.gone != nil || replacing.contains($0.id) }.count
        let accepted = new.prefix(max(0, Mark.kept - (marks.count - retiring)))
        activeSpaces = spaceMap()
        let displayID = displays().first { $0.frame == display }?.id
        if !Model.underTest, displayID.flatMap({ activeSpaces[$0] }) == nil { return new.count }
        var added: [Drawn] = []
        for mark in accepted {
            nextID += 1
            added.append(Drawn(mark: mark, since: nil, id: nextID, display: display, displayID: displayID, space: displayID.flatMap { activeSpaces[$0] }))
        }
        if !added.isEmpty {
            originalScreen = display
            latestDisplayID = displayID
            frontApp = Self.other(front)
            trackedMarks = Set(added.map(\.id))
            detach()
            marks += added
            show()
        }
        return new.count - added.count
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
        if marks.isEmpty { clear() } else { show() }
    }
    func begin(id: Int, now: Date = Date()) { if let i = marks.firstIndex(where: { $0.id == id }) { begin(i, now: now) } }
    func begin(_ index: Int, now: Date = Date()) {
        guard marks.indices.contains(index), marks[index].since == nil else { return }
        marks[index].since = now
        // One more change when it is drawn, so the view stops animating.
        let done = marks[index].mark.drawing + 0.05
        DispatchQueue.main.asyncAfter(deadline: .now() + done) { [weak self] in self?.objectWillChange.send() }
    }
    func live(_ id: Int) -> Drawn? {
        guard !hidden, var drawn = marks.first(where: { $0.id == id && $0.gone == nil && visible($0) }) else { return nil }
        if let id = drawn.displayID {
            guard let frame = displays().first(where: { $0.id == id })?.frame else { return nil }
            drawn.display = frame
        }
        return drawn
    }

    // Preflight the entire ink path. Bounds include curves and closing segments,
    // not just the control points sent by the assistant.
    struct Stroke {
        let drawn: Drawn, tip: CGPoint
        let revision: Int
        init?(_ drawn: Drawn, tip: CGPoint, revision: Int) {
            let size = drawn.display.size, mark = drawn.mark
            guard size.width > 0, size.height > 0, tip.x.isFinite, tip.y.isFinite,
                  abs(tip.x) < size.width / 2, tip.y >= 0, tip.y < 180,
                  !mark.points.isEmpty, mark.points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
            let box = mark.kind == .label ? mark.labelBox(in: size) : mark.stroke(in: size).boundingRect
            guard !box.isNull, box.minX >= -0.01, box.minY >= -0.01,
                  box.maxX <= size.width + 0.01, box.maxY <= size.height + 0.01 else { return nil }
            self.drawn = drawn; self.tip = tip; self.revision = revision
        }
        func pose(_ progress: Double, mirrored: Bool) -> (at: CGPoint, mirrored: Bool) {
            let display = drawn.display, point = drawn.mark.contact(in: display.size, progress: progress)
            // Turn the penning frame around its grid centre near an edge. Change
            // sides only when necessary, with the pencil lifted.
            let x = point.x - (mirrored ? -tip.x : tip.x)
            let flip = x < 0 || x > display.width ? !mirrored : mirrored
            return (CGPoint(x: display.minX + point.x - (flip ? -tip.x : tip.x),
                            y: display.maxY - point.y - tip.y), flip)
        }
    }
    func stroke(_ id: Int, tip: CGPoint) -> Stroke? {
        live(id).flatMap { Stroke($0, tip: tip, revision: geometryRevision) }
    }
    func advance(_ stroke: Stroke, to progress: Double, at anchor: NSPoint, mirrored: Bool, erasing: Bool = false) -> Bool {
        guard stroke.revision == geometryRevision, !hidden, (0...1).contains(progress),
              let i = marks.firstIndex(where: { $0.id == stroke.drawn.id && $0.gone == nil && visible($0) }),
              let current = marks[i].progress,
              erasing ? progress <= current : progress >= current else { return false }
        let pose = stroke.pose(progress, mirrored: mirrored)
        guard pose.mirrored == mirrored, hypot(pose.at.x - anchor.x, pose.at.y - anchor.y) < 0.01 else { return false }
        marks[i].progress = progress
        return true
    }
    func position(for drawn: Drawn, progress: Double, tip: CGPoint) -> NSPoint {
        stroke(drawn.id, tip: tip)?.pose(progress, mirrored: false).at ?? drawn.display.origin
    }
    func prepareTracing(_ ids: Set<Int>) {
        for i in marks.indices where ids.contains(marks[i].id) && marks[i].progress == nil {
            marks[i].progress = 0
        }
    }
    func cancelUnstarted(_ ids: Set<Int>) {
        marks.removeAll { ids.contains($0.id) && ($0.progress ?? 0) == 0 }
        if marks.isEmpty { clear() }
    }
    func finishTracing(_ ids: Set<Int>) {
        for i in marks.indices where ids.contains(marks[i].id) {
            marks[i].progress = 1
        }
    }
    // Where the creature stands so its pencil's point (Mascot's .penning pose, from its bottom centre) is on this
    // point of a mark, kept on the screen.
    static let pen = NSPoint(x: 76, y: 70)
    static func standing(at p: CGPoint, on display: NSRect) -> NSPoint {
        let s = NSScreen.screens.first { $0.frame == display }?.visibleFrame ?? display
        let tip = NSPoint(x: display.minX + p.x * display.width, y: display.maxY - p.y * display.height)
        return NSPoint(x: max(s.minX + 90, min(s.maxX - 90, tip.x - Self.pen.x)), y: max(s.minY, min(s.maxY - 180, tip.y - Self.pen.y)))
    }
    func discardSlideMarks(_ ids: Set<Int>) {
        marks.removeAll { ids.contains($0.id) }
        if marks.isEmpty { clear() } else { show() }
    }
    func clear() {
        marks = []; frontApp = nil; trackedMarks = []
        detach()
        for entry in panels { entry.window.orderOut(nil) }
        panels = []
    }

    func setHidden(_ hidden: Bool) {
        if hidden != self.hidden { geometryRevision += 1 }
        if hidden { detach() }
        self.hidden = hidden
        show()
    }

    // Only the most recent batch follows. No timer, image, title or content comparison.
    struct Geometry { let owner: Int; let bounds: CGRect }
    var geometry: (CGWindowID) -> Geometry? = { id in
        guard let info = WindowList.rows(id).first,
              info[kCGWindowIsOnscreen as String] as? Bool == true,
              let owner = info[kCGWindowOwnerPID as String] as? Int,
              let rect = info[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: rect), !bounds.isEmpty else { return nil }
        return Geometry(owner: owner, bounds: bounds)
    }
    private var following: (id: CGWindowID, target: Geometry)?
    private func detach() { following = nil }
    var isFollowing: Bool { following != nil }
    func follow(_ window: CGWindowID?) {
        detach()
        guard let window, !hidden, !trackedMarks.isEmpty, let target = geometry(window) else { return }
        following = (window, target)
    }
    func checkWindow() {
        guard let f = following else { return }
        guard !hidden, let target = geometry(f.id), target.owner == f.target.owner,
              target.bounds.size == f.target.bounds.size, !screen.isEmpty else { geometryRevision += 1; detach(); return }
        guard target.bounds.origin != f.target.bounds.origin else { return }
        let dx = (target.bounds.minX - f.target.bounds.minX) / screen.width
        let dy = (target.bounds.minY - f.target.bounds.minY) / screen.height
        for i in marks.indices where trackedMarks.contains(marks[i].id) {
            marks[i].mark.points = marks[i].mark.points.map { CGPoint(x: $0.x + dx, y: $0.y + dy) }
        }
        geometryRevision += 1
        following = (f.id, target)
    }
    private static func other(_ app: String?) -> String? { app == Bundle.main.bundleIdentifier ? nil : app }

    var makesPanel = !Model.underTest              // tests that need the real layer turn it on
    func show() {
        guard !hidden, makesPanel else {
            for entry in panels { entry.window.orderOut(nil) }
            return
        }
        let available = Model.underTest ? Self.actualDisplays() : displays()
        let visible = available.filter { display in
            marks.contains { self.visible($0) && ($0.displayID == display.id || ($0.displayID == nil && $0.display == display.frame)) }
        }
        panels.removeAll { entry in
            guard !visible.contains(where: { $0.frame == entry.display }) else { return false }
            entry.window.orderOut(nil)
            return true
        }
        for target in visible {
            let display = target.frame
            if let entry = panels.first(where: { $0.display == display }) {
                if entry.id == target.id { entry.window.orderFrontRegardless(); continue }
                entry.window.orderOut(nil)
                panels.removeAll { $0.display == display }
            }
            let panel = NSPanel(contentRect: display, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = .floating
            panel.collectionBehavior = [.fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false; panel.hidesOnDeactivate = false
            panel.ignoresMouseEvents = true
            panel.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: WhiteboardView(board: self, display: display, displayID: target.id))
            host.sizingOptions = []
            panel.contentView = host
            panels.append((target.id, display, panel))
            panel.orderFrontRegardless()
        }
    }
    var panelIgnoresClicks: Bool? { panels.first?.window.ignoresMouseEvents }
    var hasPanel: Bool { !panels.isEmpty }

}

// The marks, each drawn stroke by stroke over its drawing time. It only animates while one is growing.
struct WhiteboardView: View {
    @ObservedObject var board: Whiteboard
    var display: NSRect? = nil
    var displayID: UInt32? = nil
    var body: some View {
        let marks = board.marks.filter { mark in
            guard board.visible(mark) else { return false }
            if let id = mark.displayID { return id == displayID }
            return display == nil || mark.display == display
        }
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !board.growing)) { t in
            Canvas { g, size in Self.draw(marks, in: &g, size: size, now: t.date) }
        }
        .ignoresSafeArea()
    }

    static func colour(_ hex: String) -> Color { Film.colour(hex) ?? .red }

    static func draw(_ marks: [Whiteboard.Drawn], in g: inout GraphicsContext, size: CGSize, now: Date) {
        for d in marks {
            guard let since = d.since else { continue }
            g.opacity = d.gone.map { max(0, 1 - now.timeIntervalSince($0) / Whiteboard.wipeTime) } ?? 1
            let m = d.mark, part = d.progress ?? max(0, min(1, now.timeIntervalSince(since) / m.drawing))
            let at = { (p: CGPoint) in CGPoint(x: p.x * size.width, y: p.y * size.height) }
            let pts = m.points.map(at), c = colour(m.colour)
            let style = StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round, dash: m.dashed ? [12, 9] : [])
            if part == 0 { continue }
            if m.kind == .label {
                let box = m.labelBox(in: size)
                var label = g
                var reveal = box.insetBy(dx: -6, dy: -3)
                reveal.size.width = box.width * part + (part == 1 ? 12 : 6)
                label.clip(to: Path(reveal))
                label.fill(Path(roundedRect: box.insetBy(dx: -6, dy: -3), cornerRadius: 6), with: .color(.white.opacity(0.85)))
                label.draw(Text(m.text).font(.system(size: 20, weight: .heavy)).foregroundStyle(c), in: box)
                continue
            }
            let path = m.stroke(in: size)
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
