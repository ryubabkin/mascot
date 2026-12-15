// "Catch me": the mascot runs about the whole screen and a child catches it with a click, to practise
// the touchpad. While it runs, a nearly invisible layer over every screen takes all clicks, so a miss
// can't open or close anything. Positions count from the top left of the screen it runs on.
import SwiftUI
import AppKit

struct Chase: Equatable {
    static let duration = 120.0
    static let celebration = 2.0
    static let sprite = CGSize(width: 160, height: 180)
    static let centre = CGPoint(x: 80, y: 119)            // the middle of the creature inside its frame
    static let reach = CGSize(width: 200, height: 140)    // what counts as a catch: generous, for small hands

    let area: CGSize
    let began: Date
    var from: CGPoint, to: CGPoint                        // the run under way
    var departs: Date, arrives: Date, restsUntil: Date
    var catches = 0
    var caughtAt: Date?
    var missed: CGPoint?, missedAt = Date.distantPast

    init(area: CGSize, now: Date) {
        self.area = area; began = now
        let middle = CGPoint(x: area.width / 2, y: area.height / 2)
        from = middle; to = middle; departs = now; arrives = now
        restsUntil = now.addingTimeInterval(2.0)          // a moment to find it before it sets off
    }

    // Where it may go: all of the screen, keeping the whole creature visible.
    static func bounds(_ area: CGSize) -> CGRect { CGRect(x: 90, y: 130, width: max(1, area.width - 180), height: max(1, area.height - 200)) }

    // Slow at first, then faster with every catch, without a limit. Each new game starts slow again.
    var speed: Double { 120 + 28 * Double(catches) }
    var rest: Double { max(0.6, 1.6 - 0.2 * Double(catches)) }

    func position(at now: Date) -> CGPoint {
        let whole = arrives.timeIntervalSince(departs)
        let k = whole <= 0 ? 1 : min(1, max(0, now.timeIntervalSince(departs) / whole))
        return CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k)
    }

    func isRunning(at now: Date) -> Bool { now >= departs && now < arrives && !isCelebrating(at: now) }
    func isCelebrating(at now: Date) -> Bool { caughtAt.map { now.timeIntervalSince($0) < Self.celebration } ?? false }
    func isOver(at now: Date) -> Bool { now.timeIntervalSince(began) >= Self.duration }

    // Sets off for a new place once it has rested: far enough to be a real run.
    mutating func step<R: RandomNumberGenerator>(now: Date, using random: inout R) {
        guard now >= restsUntil, !isCelebrating(at: now) else { return }
        let here = position(at: now), box = Self.bounds(area)
        let wanted = min(350, Double(min(box.width, box.height)) * 0.6)
        var best = here, length = 0.0
        for _ in 0..<12 {
            let p = CGPoint(x: Double.random(in: box.minX...box.maxX, using: &random), y: Double.random(in: box.minY...box.maxY, using: &random))
            let d = hypot(p.x - here.x, p.y - here.y)
            if d > length { best = p; length = d }
            if d >= wanted { break }
        }
        from = here; to = best; departs = now
        arrives = now.addingTimeInterval(length / speed)
        restsUntil = arrives.addingTimeInterval(rest)
    }

    func hits(_ point: CGPoint, at now: Date) -> Bool {
        let p = position(at: now)
        return abs(point.x - p.x) <= Self.reach.width / 2 && abs(point.y - p.y) <= Self.reach.height / 2
    }

    // True for a catch. A miss leaves a ring where the finger landed.
    mutating func click(_ point: CGPoint, at now: Date) -> Bool {
        guard !isCelebrating(at: now) else { return false }
        guard hits(point, at: now) else { missed = point; missedAt = now; return false }
        let here = position(at: now)
        catches += 1; caughtAt = now
        from = here; to = here; departs = now; arrives = now
        restsUntil = now.addingTimeInterval(Self.celebration)
        return true
    }
}

struct ChaseView: View {
    @ObservedObject var model: Model
    let showsGame: Bool            // other screens only block clicks

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.02)                      // nearly invisible, but it takes the clicks
            if showsGame {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { t in
                    if let chase = model.chase { scene(chase, at: t.date) }
                }
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder private func scene(_ chase: Chase, at now: Date) -> some View {
        let p = chase.position(at: now)
        let ring = now.timeIntervalSince(chase.missedAt)
        ZStack(alignment: .topLeading) {
            if let miss = chase.missed, ring < 0.7 {
                Circle().stroke(Color.orange.opacity(1 - ring / 0.7), lineWidth: 5)
                    .frame(width: 24 + ring * 80, height: 24 + ring * 80).position(miss)
            }
            Creature(mood: chase.isCelebrating(at: now) ? .celebrating : chase.isRunning(at: now) ? .running : .idle,
                   time: now.timeIntervalSinceReferenceDate, look: chase.isRunning(at: now) ? (chase.to.x >= chase.from.x ? 1 : -1) : 0)
                .frame(width: Chase.sprite.width, height: Chase.sprite.height)
                .offset(x: p.x - Chase.centre.x, y: p.y - Chase.centre.y)
            VStack(spacing: 4) {
                Text(verbatim: chase.catches == 0 ? Language.pick("Catch me!", "Тікаю!") : "★ \(chase.catches)")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                Text(Language.pick("Esc to stop", "Esc — зупинити")).font(.system(size: 12, design: .rounded)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24).padding(.vertical, 8)
            .background(.regularMaterial, in: .rect(cornerRadius: 18))
            .frame(maxWidth: .infinity).padding(.top, 44)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// Takes the press itself, so a finger that slides while pressing still counts. Both buttons count.
final class ChaseHost<V: View>: NSHostingView<V> {
    var pressed: ((CGPoint) -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    private func press(_ event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        pressed?(isFlipped ? p : CGPoint(x: p.x, y: bounds.height - p.y))
    }
    override func mouseDown(with event: NSEvent) { press(event) }
    override func rightMouseDown(with event: NSEvent) { press(event) }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
}

final class ChasePanel: NSPanel {
    var stop: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) { if event.keyCode == 53 { stop?() } }   // Esc; other keys do nothing
    override func cancelOperation(_ sender: Any?) { stop?() }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

// The click-taking layer on every screen, made when a game starts and removed when it ends.
@MainActor final class ChaseScreens {
    private(set) var panels: [ChasePanel] = []

    func show(_ model: Model, playOn screen: NSScreen) {
        hide()
        for s in NSScreen.screens {
            let panel = ChasePanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = .screenSaver                     // above the menu bar and the Dock
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false; panel.hidesOnDeactivate = false
            panel.ignoresMouseEvents = false
            panel.isReleasedWhenClosed = false
            panel.stop = { [unowned model] in model.endChase() }
            let play = s == screen
            let host = ChaseHost(rootView: ChaseView(model: model, showsGame: play))
            host.sizingOptions = []
            host.pressed = { [unowned model] point in if play { model.chasePress(point) } }
            panel.contentView = host
            panel.setFrame(s.frame, display: true)
            panel.orderFrontRegardless()
            if play { panel.makeKey(); panel.makeFirstResponder(host.superview) }
            panels.append(panel)
        }
    }

    func hide() {
        panels.forEach { $0.orderOut(nil) }
        panels = []
    }
}
