import SwiftUI
import AppKit
import Combine
import WebKit
import EventKit

let ink = Color(red: 0.24, green: 0.11, blue: 0.05)

// MARK: - Mascot and cloud

// Where the mascot sits under the cloud: in the middle, or to one side near a screen edge,
// so that it never moves when the cloud opens. The creature and its cloud are drawn on a layer as large as the
// screen they are on: "origin" is where they are on it (top left, in
// the layer's own points), "stage" where a performance is drawn; "cloud" is where the cloud was laid out, read for clicks.
@MainActor final class Placement: ObservableObject {
    @Published var side = HorizontalAlignment.center
    @Published var origin = CGPoint.zero
    @Published var cloudDrop = 0.0
    @Published var stage: CGPoint?
    var cloud = CGRect.zero
}

let mascotWidth = 160.0, cloudWidth = 340.0, margin = 10.0
// The mascot's drawing with its room on both sides (Mascot.room): what the window must hold.
let mascotFrame = mascotWidth + 2 * Mascot.room
let mascotHeight = 106.0          // the creature's own height, above its anchor

// Only the creature itself reacts to clicks and drags.
struct CreatureArea: Shape {
    func path(in r: CGRect) -> Path { Path(CGRect(x: r.midX - mascotWidth / 2 + 8, y: r.minY + 72 + Mascot.above, width: mascotWidth - 16, height: r.height - 74 - Mascot.above)) }
}

// When the mascot is drawn again: only when its picture changes. Standing idle that is the blink,
// twice every 4.5 seconds; every other mood is drawn 12 times a second (6 with the battery saver).
// It is asked from the key clock (KeyPoll), which also notices a change of mood at once.
@MainActor final class FrameClock: ObservableObject {
    @Published private(set) var date = Date()
    private(set) var mood: Mood?
    private var pack = CharacterPack.chosen
    private var face: Expression?           // a reply's expression shows, and goes, at once too
    private var eyes: String?               // where its eyes follow the pointer: a new way is drawn at once, not at the film's next frame
    private var next = Date.distantPast
    private var round: Date?                // when the round of the scene passing the time ends: a new round, its exit, or the next scene is drawn at once
    private(set) var frames = 0             // for tests

    // Returns whether the mood changed. "slack": half the time between two looks, so a frame isn't a look late.
    @discardableResult func look(_ model: Model, now: Date = Date(), slack: Double = 0.012) -> Bool {
        let new = model.mood(at: now), changed = new != mood, chosen = CharacterPack.chosen, shown = model.expression(at: now)
        let began = new == .pastime ? model.pastime?.until : nil, gaze = model.gaze(in: new, at: now)
        guard changed || chosen != pack || shown != face || began != round || gaze != eyes || now >= next.addingTimeInterval(-slack) else { return false }
        mood = new; pack = chosen; face = shown; round = began; eyes = gaze; frames += 1; date = now
        // A film is drawn again only when its picture changes; while it is on its way, at the usual rate. A countdown above it shows seconds.
        var wait = model.filmWait(for: new, at: now) ?? 1.0 / 12
        // Its body goes round at the round's end, wherever its frames would next change.
        if new == .pastime, let until = model.pastime?.until { wait = min(wait, max(0.02, until.timeIntervalSince(now))) }
        if model.focus != nil || !model.countdowns.isEmpty || model.build != nil { wait = min(wait, max(0.02, 1 - now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1))) }
        next = now.addingTimeInterval(wait)
        return changed
    }
}

// The creature and the time badges above it, drawn again at each frame of the clock.
struct MascotFrame: View {
    @ObservedObject var model: Model
    @ObservedObject var clock: FrameClock

    private func badge(_ words: String, _ symbol: String) -> some View {
        Label(words, systemImage: symbol)
            .font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit().lineLimit(1)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .glassEffect(.regular, in: .capsule)
    }

    var body: some View {
        let now = clock.date, mood = model.mood(at: now)
        FilmView(shapes: model.filmShapes(for: mood, at: now), above: Mascot.above)
            .scaleEffect(x: model.tracingMirrored && mood == .penning ? -1 : 1, y: 1)
            .opacity(mood == .performing ? 0.001 : 1)       // the stage shows it then; this one still takes clicks
            .overlay(alignment: .top) {
                // How long is left, in the empty space above the creature.
                if !model.presenting && !model.showsCloud && (model.focus != nil || model.countdowns.contains { $0.kind == nil } || model.build != nil) {
                    VStack(spacing: 3) {
                        if model.builds.count == 2 { badge(Language.pick("2 tasks", "2 завдання"), "hammer.fill") }
                        else if let build = model.build { badge(Language.pick("\(build.project) · \(build.minutes(now)) min", "\(build.project) · \(build.minutes(now)) хв"), "hammer.fill") }
                        if let focus = model.focus {
                            badge(Language.pick("\(focus.left(now)) min", "\(focus.left(now)) хв"), focus.onBreak ? "cup.and.saucer.fill" : "brain.head.profile")
                        }
                        if let next = model.countdowns.first(where: { $0.kind == nil }) {
                            let plain = model.countdowns.filter { $0.kind == nil }
                            let more = plain.count > 1 ? " +\(plain.count - 1)" : ""
                            badge((next.name.isEmpty ? "" : next.name + " ") + Countdown.clock(next.left(now)) + more, "timer")
                        }
                    }
                    .padding(.top, Mascot.above + max(0, 42 - 22 * Double([model.build != nil, model.focus != nil, model.countdowns.contains { $0.kind == nil }].filter { $0 }.count - 1))).allowsHitTesting(false)
                }
            }
    }
}

struct Root: View {
    @ObservedObject var model: Model
    @ObservedObject var placement: Placement
    var clock: FrameClock
    var drag: (Bool) -> Void
    var settings: () -> Void
    var resized: (CGSize) -> Void

    private var tailX: Double {
        placement.side == .leading ? mascotFrame / 2 : placement.side == .trailing ? cloudWidth - mascotFrame / 2 : cloudWidth / 2
    }

    var body: some View {
        VStack(alignment: placement.side, spacing: 0) {
            // The top of the mascot's frame is empty, so the cloud reaches into it. The cloud stays
            // on top, so nothing of the mascot can take a click meant for its buttons.
            if model.showsCloud {
                Cloud(model: model, tailX: tailX, below: placement.cloudDrop > 0)
                    .dropDestination(for: URL.self) { urls, _ in _ = model.attach(urls) }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { placement.cloud = $0 }
                    .onDisappear { placement.cloud = .zero }
                    .offset(y: placement.cloudDrop)
                    .padding(.bottom, -40 - Mascot.above).zIndex(1)
            }
            MascotFrame(model: model, clock: clock)
            .contentShape(CreatureArea())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Language.pick("Claude, your desktop assistant", "Claude, ваш помічник"))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.summon() }
            .accessibilityAction(named: Text(Language.pick("Settings", "Налаштування"))) { settings() }
            .gesture(DragGesture(minimumDistance: 3).onChanged { _ in drag(false) }.onEnded { _ in drag(true) })
            .onTapGesture(count: 2) { model.summon() }
            .onTapGesture { model.clicked() }
            .contextMenu {
                Button(Language.pick("Settings…", "Налаштування…")) { settings() }
                Button(Language.pick("Bring stickers to this desktop", "Перенести стікери на цей робочий стіл")) { NotificationCenter.default.post(name: .boardHere, object: nil) }
            }
            .dropDestination(for: URL.self) { urls, _ in _ = model.attach(urls) }
        }
        .padding(.horizontal, margin / 2).padding(.top, margin)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { resized($0) }
        .offset(x: placement.origin.x, y: placement.origin.y)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // A performance, on the same layer: clicks pass through it to the creature underneath, or to what is behind.
        .overlay(alignment: .topLeading) {
            if let at = placement.stage { StageView(model: model).offset(x: at.x, y: at.y).allowsHitTesting(false) }
        }
    }
}

// MARK: - Window

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }   // lets a question card take a typed answer

    // A clear window without a frame that stays above others, on every desktop.
    static func floating(_ frame: NSRect = .zero) -> Panel {
        let p = Panel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.hidesOnDeactivate = false
        return p
    }

    // The app is never the active one and has no Edit menu, so ⌘C and its relatives are passed on here.
    // By key position, so they work with a Ukrainian keyboard layout too.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let actions: [UInt16: Selector] = [8: #selector(NSText.copy(_:)), 9: #selector(NSText.paste(_:)), 7: #selector(NSText.cut(_:)), 0: #selector(NSResponder.selectAll(_:))]
        if event.modifierFlags.intersection([.command, .control, .option]) == .command, let action = actions[event.keyCode],
           firstResponder?.tryToPerform(action, with: self) == true { return true }
        return super.performKeyEquivalent(with: event)
    }
}

final class ClickThroughHost<V: View>: NSHostingView<V> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // A click in the cloud (above the mascot) gives it the keyboard, so selected text can be copied.
    var inCloud: (NSPoint) -> Bool = { $0.y > 190 }
    override func mouseDown(with event: NSEvent) {
        if inCloud(event.locationInWindow) { window?.makeKey() }
        super.mouseDown(with: event)
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    let placement = Placement()
    let settings = SettingsWindow(), tools = ToolWindows()
    let fnKey = FnKey()
    let board = BoardWall()
    private var errands: Errands?
    private var asleep = false, locked = false         // the displays off; the screen locked (or another user's)
    private var watchingTyping: AnyCancellable?
    var panel: Panel!
    var anchor = NSPoint.zero            // the mascot's bottom centre on screen: a drag or an act moves it, and it stays there
    var size = NSSize(width: mascotFrame + margin, height: 180 + Mascot.above + margin)
    var dragStart: (mouse: NSPoint, anchor: NSPoint)?
    private var shake = Wiggle(travel: 25, turns: 5), stroke = Wiggle(travel: 14, turns: 4), watchingSaver: AnyCancellable?
    let clock = FrameClock()
    private var strokeLooked = 0.0
    private(set) var content = NSRect.zero      // the creature and its cloud, on screen

    // While it performs, it has room around it on its layer: the stage, standing where the creature stands.
    func updateStage(now: Date = Date()) {
        guard panel.isVisible, model.mood(at: now) == .performing else { if placement.stage != nil { placement.stage = nil }; return }
        let at = CGPoint(x: anchor.x - StageView.size.width / 2 - panel.frame.minX, y: panel.frame.maxY - content.minY - StageView.size.height)
        if placement.stage != at { placement.stage = at }
    }
    // Where a performance is drawn, on screen.
    var stageFrame: NSRect? {
        placement.stage.map { NSRect(x: panel.frame.minX + $0.x, y: panel.frame.maxY - $0.y - StageView.size.height, width: StageView.size.width, height: StageView.size.height) }
    }

    // Where the creature is on screen.
    private var creature: NSRect { NSRect(x: anchor.x - mascotWidth / 2 + 8, y: content.minY, width: mascotWidth - 16, height: mascotHeight) }
    // Where the cloud is on screen, while it is open.
    var cloudFrame: NSRect {
        let c = placement.cloud
        return model.showsCloud && !c.isEmpty ? NSRect(x: panel.frame.minX + c.minX, y: panel.frame.maxY - c.maxY, width: c.width, height: c.height) : .zero
    }
    // The layer takes a click only over the creature or its open cloud; anywhere else it passes to what is behind.
    // Asked whenever the pointer moves, and with the key clock. A press that began on it (a drag, a selection in the
    // cloud) keeps it until the button is let go, wherever the pointer goes meanwhile.
    func passClicks(pointer: NSPoint) {
        // A menu or a text selection runs its own loop and may keep the button's release from the monitors.
        let buttons = NSEvent.pressedMouseButtons != 0
        if !buttons { pressedHere = false }
        let over = creature.contains(pointer) || cloudFrame.contains(pointer) || (buttons && (dragStart != nil || pressedHere))
        if panel.ignoresMouseEvents == over { panel.ignoresMouseEvents = !over }
    }
    private var pressedHere = false, mouseWatch: [Any] = []
    // The pointer, watched as it moves (over other apps too: its place only), so the layer turns at once.
    func watchMouse() {
        let moved: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: moved.union([.leftMouseUp, .rightMouseUp]), handler: { [weak self] e in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.passClicks(pointer: NSEvent.mouseLocation)
                if e.type == .leftMouseUp || e.type == .rightMouseUp { self.model.whiteboard.checkWindow(); self.orderPeek() }      // a click may have brought a window forward
                if e.type == .leftMouseUp && self.dragStart != nil { self.drag(true) }       // its window went away mid-drag, and the drag's end with it
            }
        }) { mouseWatch.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: moved.union([.leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp]), handler: { [weak self] e in
            MainActor.assumeIsolated {
                guard let self else { return }
                if e.type == .leftMouseDown || e.type == .rightMouseDown { self.pressedHere = e.window === self.panel }
                if e.type == .leftMouseUp || e.type == .rightMouseUp { self.pressedHere = false }
                if e.type == .leftMouseUp && e.window !== self.panel && self.dragStart != nil { self.drag(true) }
                self.passClicks(pointer: NSEvent.mouseLocation)
            }
            return e
        }) { mouseWatch.append(l) }
    }

    // The pointer moved to and fro over it, with no button held, is stroking. Only its position is read.
    func lookForStroking(pointer: NSPoint, buttons: Int, time: Double) {
        guard panel.isVisible, buttons == 0, creature.contains(pointer) else { stroke.reset(); return }
        if stroke.feed(x: pointer.x, time: time) { model.petted() }
    }
    private(set) var peekPanel: Panel?
    private var peekHost: Int?, escWatch: [Any] = []
    // Just below the window it hides behind, again after anything may have changed which window is in front.
    func orderPeek() {
        guard let peekHost, let small = peekPanel, small.isVisible else { return }
        // Closed or minimised: nothing to hide behind now (the game sees it at its next look).
        guard WindowList.current().contains(where: { $0.id == peekHost }) else { small.orderOut(nil); return }
        small.order(.below, relativeTo: peekHost)
    }
    private var watching: AnyCancellable?
    let chaseScreens = ChaseScreens()
    private var watchingChase: AnyCancellable?, watchingPresenting: AnyCancellable?, watchingHiding: AnyCancellable?

    private var mascotScreen: NSScreen? { Self.screen(nearest: anchor) }
    // The screen the point is on, or the nearest one when it is on none (the creature dragged partly off the edge).
    static func screen(nearest p: NSPoint) -> NSScreen? {
        let away = { (f: NSRect) -> CGFloat in let dx = max(f.minX - p.x, 0, p.x - f.maxX), dy = max(f.minY - p.y, 0, p.y - f.maxY); return dx * dx + dy * dy }
        return NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.screens.min { away($0.frame) < away($1.frame) }
    }

    // While it runs about, its own window is away and the game layer covers the screens.
    // Afterwards it stands where it was caught last, or where the game ended, not where it was before.
    private var chasedOn: NSRect?
    func chasing(_ on: Bool) {
        if on, !model.buddyHidden, let screen = mascotScreen {
            panel.orderOut(nil)
            chasedOn = screen.frame
            chaseScreens.show(model, playOn: screen)
        } else {
            chaseScreens.hide()
            if let s = chasedOn, let p = model.chaseEndedAt { cameOut(at: Self.afterChase(p, on: s)) }
            chasedOn = nil; model.chaseEndedAt = nil
            if !model.buddyHidden { panel.orderFrontRegardless() }
        }
    }
    // The creature's middle in the chase (from the top left of its screen) to where its feet are, on screen.
    static func afterChase(_ p: CGPoint, on s: NSRect) -> NSPoint {
        NSPoint(x: s.minX + p.x, y: s.maxY - (p.y - Chase.centre.y + Chase.sprite.height - 20))
    }
    // Out of a game or a hiding place: it is there, kept on a screen, and that is where it is found after a restart.
    func cameOut(at p: NSPoint) {
        anchor = Self.rescued(p, screens: Self.screens); place()
        if !Model.underTest { UserDefaults.standard.set([anchor.x, anchor.y], forKey: "mascotAt") }
    }

    // While it hides, the mascot's own window is away and a small one shows the part that sticks out. Behind a window,
    // that small one is put just below it, so whatever is in front of the window is in front of it too, as
    // it would be of anything behind that window; behind the screen's edge or a line seen on it, it floats as before.
    // Esc brings it out, wherever the keyboard is (the design: whatever it does on the desktop stops): from the walk
    // to its hiding place until it is out again.
    func watchEsc(_ on: Bool) {
        if !on { for k in escWatch { NSEvent.removeMonitor(k) }; escWatch = []; return }
        guard escWatch.isEmpty else { return }
        let esc: (NSEvent) -> Void = { [weak self] e in if e.keyCode == 53 { MainActor.assumeIsolated { self?.model.stopHiding() } } }
        if let g = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: esc) { escWatch.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { esc($0); return $0 }) { escWatch.append(l) }
    }
    func show(_ peek: Peek?) {
        guard let peek else {
            peekPanel?.orderOut(nil); peekPanel = nil; peekHost = nil
            cameOut(at: anchor)          // where it hid, onto the screen if it peeked in from its edge
            if !panel.isVisible && !model.buddyHidden { panel.orderFrontRegardless() }
            return
        }
        panel.orderOut(nil)
        if model.buddyHidden { peekPanel?.orderOut(nil); return }      // the whole screen is the user's while presenting
        let small = peekPanel ?? {
            let p = Panel.floating()
            p.becomesKeyOnlyIfNeeded = true
            peekPanel = p
            return p
        }()
        if peek.covered { small.orderOut(nil); return }   // something is in front of its hiding place
        let host = ClickThroughHost(rootView: PeekView(peek: peek) { [unowned self] in model.found() })
        host.sizingOptions = []
        small.contentView = host
        small.setFrame(WindowList.flip(peek.spot.frame(more: peek.more), NSScreen.top), display: true)
        if let host = peek.spot.host, peek.spot.line == nil {
            small.level = .normal
            peekHost = host.id; small.order(.below, relativeTo: host.id)
        } else {
            peekHost = nil
            small.level = .statusBar
            small.orderFrontRegardless()
        }
    }

    func makePanel() {
        panel = Panel.floating(NSRect(origin: .zero, size: size))
        // Not on every desktop: macOS would show it there in its last pose as soon as a switch ends.
        // It belongs to one, and is brought to the new one on each switch, already arriving.
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .stationary]
        panel.becomesKeyOnlyIfNeeded = true
        let host = ClickThroughHost(rootView: Root(model: model, placement: placement, clock: clock,
            drag: { [unowned self] ended in drag(ended) },
            settings: { [unowned self] in settings.show(model) },
            resized: { [unowned self] new in
                // After the layout pass: resizing a window in the middle of one is not allowed.
                DispatchQueue.main.async { self.size = new; self.place() }
            }))
        host.sizingOptions = []
        host.inCloud = { [unowned self] p in placement.cloud.contains(CGPoint(x: p.x, y: panel.frame.height - p.y)) }
        panel.contentView = host
        panel.ignoresMouseEvents = true          // until the pointer is over the creature or its cloud (passClicks)
        if let screen = NSScreen.main?.visibleFrame {
            // Where it was left last time (its screen gone: the nearest place on one there is); the first time ever, a corner.
            let saved = (Model.underTest ? nil : UserDefaults.standard.array(forKey: "mascotAt") as? [Double]).flatMap { $0.count == 2 ? NSPoint(x: $0[0], y: $0[1]) : nil }
            anchor = saved.map { Self.rescued($0, screens: Self.screens) } ?? Self.firstSpot(on: screen)
        }
        screensWere = Self.displays
        place()
    }

    // What it may perceive of itself and its own things (Desktop.swift), from the top left of the main screen.
    func wirePerception() {
        model.creatureFrame = { [unowned self] in panel.isVisible ? WindowList.flip(creature, NSScreen.top) : nil }
        model.ownThings = { [unowned self] in
            let top = NSScreen.top, wb = model.whiteboard
            var own: [(what: String, frames: [CGRect])] = []
            let notes = board.shownFrames
            if !notes.isEmpty { own.append(("the board, \(notes.count) sticker\(notes.count == 1 ? "" : "s") in view", notes.map { WindowList.flip($0, top) })) }
            let marked = wb.showing.flatMap { drawn in
                drawn.mark.points.map { NSPoint(x: drawn.display.minX + $0.x * drawn.display.width, y: drawn.display.maxY - $0.y * drawn.display.height) }
            }
            if !marked.isEmpty { own.append(("your marks", [WindowList.flip(marked.dropFirst().reduce(NSRect(origin: marked[0], size: .zero)) { $0.union(NSRect(origin: $1, size: .zero)) }.insetBy(dx: -1, dy: -1), top)])) }
            if cloudFrame != .zero { own.append(("your cloud, open", [WindowList.flip(cloudFrame, top)])) }
            return own
        }
    }
    func watchSharingVisibility() {
        watchingPresenting = model.$presenting.removeDuplicates()
            .combineLatest(model.$hideBuddyWhileSharing.removeDuplicates())
            .dropFirst()
            .sink { [unowned self] sharing, hide in
                if sharing { board.hideForSharing() }
                if sharing || model.presenting { setBuddyHidden(sharing && hide) }
            }
    }

    private func setBuddyHidden(_ hidden: Bool) {
        if hidden {
            panel.orderOut(nil); placement.stage = nil; peekPanel?.orderOut(nil)
            chaseScreens.hide()
            DispatchQueue.main.async { [weak self] in self?.model.endChase(); self?.model.stopHiding() }
        } else if !panel.isVisible && model.chase == nil && model.peek == nil {
            panel.orderFrontRegardless()
            if model.typing { panel.makeKey() }
        }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        makePanel()
        model.watchSharing(now: Date())
        if !model.buddyHidden { panel.orderFrontRegardless() }
        watching = model.$peek.removeDuplicates().dropFirst().sink { [unowned self] in show($0) }
        model.chaseArea = { [unowned self] in mascotScreen?.frame.size ?? .zero }
        watchingChase = model.$chase.map { $0 != nil }.removeDuplicates().dropFirst().sink { [unowned self] in chasing($0) }
        watchingHiding = model.$hiding.map { $0 != nil }.combineLatest(model.$hidingSoon).map { $0 || $1 }.removeDuplicates().dropFirst()
            .sink { [unowned self] in watchEsc($0) }
        watchSharingVisibility()
        // Anything that takes the screen away ends the game.
        for name in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.model.endChase(); self?.model.stopHiding() } }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.screensChanged() } }
        for (name, asleep) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false)] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.asleep = asleep; self?.rest() } }
        }
        // A locked screen, or another user's session in front: nobody sees it or holds its key either.
        for (name, locked) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
            DistributedNotificationCenter.default().addObserver(forName: .init(name), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated {
                self?.locked = locked; self?.rest()
                if locked { self?.model.endChase(); self?.model.stopHiding() } else { self?.model.cameBackAt = Date() }
            } }
        }
        for (name, away) in [(NSWorkspace.sessionDidResignActiveNotification, true), (NSWorkspace.sessionDidBecomeActiveNotification, false)] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.locked = away; self?.rest() } }
        }
        model.releaseKeyboard = { [unowned self] in DispatchQueue.main.async { self.releaseKeyboard() } }
        Model.freshLimits()      // before the helper starts: a restart drops the day's limits
        model.warmUp()
        fnKey.onEvent = { [unowned self] event in
            switch event {
            case .holdStarted: model.holdToTalk(true)
            case .holdEnded: model.holdToTalk(false)
            case .holdCancelled: model.holdCancelled()
            // Open but clicked away from: bring the keyboard back instead of closing.
            case .typeLine:
                model.holdCancelled()
                if model.typing && !panel.isKeyWindow && !model.buddyHidden { panel.makeKey() } else { model.summonTyping() }
            }
        }
        fnKey.start()
        if Permission.firstStart() { settings.show(model) }      // what macOS must allow, listed at the first start
        makeErrands()
        // Drawn or pointed at: it goes to the first new mark and plays the scene its tool named there.
        model.pointByHand = { [weak self] target, display, seconds, verify, done in
            guard let runner = self?.errands else { done(false); return }
            runner.point(target, display: display, seconds: seconds, stillThere: verify, done: done)
        }
        model.penAhead = { [unowned self] at in errands?.ahead(to: at) }
        model.drawMarks = { [unowned self] new, replacing, scene, seconds, given in
            guard let errands else { given(); return "" }
            return errands.draw(new, replacing: replacing, scene: scene, seconds: seconds, begin: given)
        }
        model.wipeMarks = { [unowned self] at, scene, seconds, given in
            errands?.wipe(at: at, scene: scene, seconds: seconds, arrived: given)
        }
        // A board tool's sticker: the board is read now, and it goes beside the sticker, or where it was.
        model.boardCapability.perform = { [unowned self] id, scene, seconds, reply in
            board.refresh()
            // For the debug log: whether it carries or goes to the sticker, and if not, why, by name.
            let log = { (kind: String, why: String) in self.model.record(["event": "act", "kind": kind, "scene": self.model.logName(scene), "why": why]) }
            guard let change = board.claim(id) else {
                log("stays", BoardWall.shown ? "sticker not in view" : "board hidden")
                return reply(.outOfView)
            }
            // The note itself is carried and written: see StickerCarry.
            let carry = StickerCarry(id: id, change: change, board: board, screen: { note in NSScreen.screens.first { $0.frame.intersects(note) }?.visibleFrame ?? .zero },
                                     stands: { [unowned self] in (anchor, model.walkDir) })
            if UsageLog.enabled { carry.onContact = { [weak self] in self?.model.record($0) } }
            guard let errands, errands.whyStays(asked: false, change: true) == nil else {
                log("stays", errands?.whyStays(asked: false, change: true) ?? "no walker"); carry.finish()
                return reply(.stayed(errands?.stays(change: true) ?? ""))
            }
            let last = Errands.Act(at: .zero, scene: scene, seconds: seconds)
            let writing = errands.playing(last) ?? 0.8
            let acts = carry.acts(scene: scene, seconds: seconds, writing: writing)
            guard !acts.isEmpty else { carry.finish(); return reply(.unreachable) }
            // Behind the stickers it is already seeing to, in turn.
            // join invokes ended exactly once, including refusal, replacement and Stop.
            guard let before = errands.join(acts, ended: {
                carry.ended()
                reply(carry.completed ? .finished(carry.kind) : .interrupted)
            }, began: { carry.begin() }) else { log("stays", "may not move"); return }
            if before > 0 { carry.wait() }
            log(carry.kind.rawValue, before > 0 ? "to the sticker, after \(before) before it" : "to the sticker")
        }
        model.drawingScreen = { [unowned self] in mascotScreen?.frame }
        // Movements: going somewhere plays its scene there; walking to hide is told once there. Going is kept
        // on a screen; a hiding place may be just off one (it peeks in from the edge).
        model.goTo = { [unowned self] at, scene, seconds, reply in
            let target = Self.rescued(at, screens: Self.screens)
            guard let errands else { return reply(false, "Cannot move here.") }
            var reached = false
            let act = Errands.Act(at: target, scene: scene, seconds: seconds, arrived: { [weak self] in
                guard let self else { return }
                reached = hypot(self.anchor.x - target.x, self.anchor.y - target.y) < 1
            })
            errands.go([act], asked: true, ended: {
                reply(reached, reached ? "You arrived at the target." : "You did not reach the target.")
            })
        }
        model.stopWalking = { [unowned self] in errands?.stop() }
        model.boardCapability.frame = { [unowned self] id in board.refresh(); return board.frame(of: id) }
        wirePerception()
        model.boardCapability.refresh = { [unowned self] in
            for delay in [0.6, 1.5, 3.0] { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.board.refresh() } }
        }
        board.start()
        // macOS says a desktop switch is over only after it has drawn the windows there, so the switch
        // is noticed sooner by asking which desktop is showing, 40 times a second: the mascot goes
        // invisible at once and comes back arriving.
        lastSpace = Desktops.activeID; lastSpaces = Desktops.spaces()
        model.spacesSeen = model.whiteboard.spaceMap()
        model.bodyDisplays = { [unowned self] in errands?.displaysInUse }
        watchMouse()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.model.desktopChanged()
                self?.errands?.resumeDrawing()
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.whiteboard.checkWindow(); self?.orderPeek()
                if !Model.underTest, TimeBook.shared.enabled { TimeBook.shared.appSwitched() } }
        }
        _ = KeyPoll.shared.add { [weak self] in
            guard let self else { return }
            let now = Desktops.activeID
            if now != self.lastSpace {
                self.lastSpace = now
                // Only a switch on its own screen moves it; one on another screen leaves it be (nil: can't tell, so it follows).
                let spaces = Desktops.spaces(), screen = Desktops.name(of: self.standsOn), changed = Desktops.changed(from: self.lastSpaces, to: spaces, on: screen)
                let step = Desktops.step(from: self.lastSpaces, to: spaces, on: screen)
                self.lastSpaces = spaces
                if changed != false { self.followToDesktop(step: step) }
            }
            self.frame()
        }
        model.onSetupChanged = { [unowned self] in board.refresh() }
        model.openSettings = { [unowned self] in settings.show(model) }
        model.openTool = { [unowned self] tool, file in tools.show(tool, model, file: file) }
        model.boardCapability.cards = { [unowned self] in board.cards }
        model.boardCapability.ready = { [unowned self] in board.hasRead }
        model.boardCapability.unseen = { [unowned self] in board.unseen }
        board.onImportance = { [unowned self] id, importance in model.setBoardImportance(id, importance) }
        board.faded = { [unowned self] card in model.boardMemory.faded(card, now: Date()) }
        model.boardMemoryFile = Setup.profile.file("board-reminders.json")      // the old coach's file: its notes' memory reads on
        Creature.source = { [unowned self] mood, at, dir in model.filmShapes(for: mood, at: at, dir: dir) }
        let sinceInput = {
            [CGEventType.keyDown, .mouseMoved, .leftMouseDown, .scrollWheel].map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? .infinity
        }
        model.sinceInput = sinceInput
        model.userPresent = { sinceInput() < 120 }
        model.inCall = { Sound.inCall(SoundWatch.shared.apps()) }
        watchTyping()
        watchingSaver = model.$saving.removeDuplicates().dropFirst().sink { on in KeyPoll.shared.slow = on }
    }

    // Asked from the key clock: draws the mascot when its picture changes, puts the stage up or away
    // when a performance begins or ends (and keeps it in place meanwhile), and looks for stroking
    // 20 times a second. No clock of its own.
    func frame(now: Date = Date()) {
        model.sceneEnded(now: now)
        let changed = clock.look(model, now: now, slack: KeyPoll.shared.slow ? 0.025 : 0.012)
        if changed || clock.mood == .performing || placement.stage != nil { updateStage(now: now) }
        passClicks(pointer: NSEvent.mouseLocation)
        let uptime = ProcessInfo.processInfo.systemUptime
        if uptime - strokeLooked >= 0.045 {
            strokeLooked = uptime
            lookForStroking(pointer: NSEvent.mouseLocation, buttons: NSEvent.pressedMouseButtons, time: uptime)
        }
    }

    // When the line closes, the keyboard goes back at once to the window it came from,
    // before anything reads the selected text there.
    func watchTyping() {
        watchingTyping = model.$typing.removeDuplicates().dropFirst().sink { [unowned self] on in
            if on { rememberFront(); if !model.buddyHidden { panel.makeKey() } }
            else { giveKeyboardBack() }
        }
    }

    // Quit waits for the goodbye.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.leftAt == nil else { return .terminateLater }
        model.endChase(); model.stopHiding()
        model.leftAt = Date()
        // A run-loop timer, not the main queue: while macOS waits for this reply, work queued there
        // may never run (it didn't when the quit came from queued work, and the app hung).
        let timer = Timer(timeInterval: Model.goodbyeTime, repeats: false) { _ in
            MainActor.assumeIsolated { NSApp.reply(toApplicationShouldTerminate: true) }
        }
        RunLoop.main.add(timer, forMode: .common)
        RunLoop.main.add(timer, forMode: .modalPanel)
        return .terminateLater
    }

    func applicationWillTerminate(_ n: Notification) { model.shutDown(); UsageLog.settled() }

    // Where it sits the very first time, before it was ever moved: the bottom right corner. It is no home: nothing
    // brings it back here; it stays where a drag or an act left it.
    static func firstSpot(on screen: NSRect) -> NSPoint { NSPoint(x: screen.maxX - mascotWidth / 2 - 30, y: screen.minY + 20) }

    // Only if the display it was on has gone, or its feet are on no screen: it comes onto the nearest screen there is,
    // as near as it can to where it was, in that screen's free area (clear of the Dock and the menu bar).
    static func rescued(_ anchor: NSPoint, screens: [(frame: NSRect, visible: NSRect)]) -> NSPoint {
        let feet = NSPoint(x: anchor.x, y: anchor.y + 20)
        guard !screens.contains(where: { $0.frame.insetBy(dx: -2, dy: -2).contains(feet) }) else { return anchor }
        let distance = { (r: NSRect) in hypot(max(r.minX - feet.x, 0, feet.x - r.maxX), max(r.minY - feet.y, 0, feet.y - r.maxY)) }
        guard let near = screens.min(by: { distance($0.frame) < distance($1.frame) })?.visible else { return anchor }
        return NSPoint(x: min(max(anchor.x, near.minX + mascotWidth / 2), near.maxX - mascotWidth / 2), y: min(max(anchor.y, near.minY), near.maxY - mascotHeight))
    }
    static var screens: [(frame: NSRect, visible: NSRect)] { NSScreen.screens.map { ($0.frame, $0.visibleFrame) } }
    // The displays by their number, to follow one that was moved in the arrangement.
    static var displays: [UInt32: NSRect] {
        Dictionary(NSScreen.screens.compactMap { s in (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { ($0.uint32Value, s.frame) } }) { a, _ in a }
    }
    // Its display moved in the arrangement (not gone): it moves with it, keeping its place on it.
    static func followed(_ anchor: NSPoint, was: [UInt32: NSRect], now: [UInt32: NSRect]) -> NSPoint {
        let feet = NSPoint(x: anchor.x, y: anchor.y + 20)
        guard let on = was.first(where: { $0.value.insetBy(dx: -2, dy: -2).contains(feet) }), let new = now[on.key] else { return anchor }
        return NSPoint(x: anchor.x + new.minX - on.value.minX, y: anchor.y + new.minY - on.value.minY)
    }

    // Keep the feet at the drag anchor. Flip the cloud below when it fits there.
    // Its usual bottom is 180 + above - (40 + above) above the feet.
    static func layout(for anchor: NSPoint, height: Double, cloud: Bool, screen: NSRect) -> (bottom: Double, drop: Double) {
        let feet = min(anchor.y, max(screen.minY, screen.maxY - mascotHeight))
        guard cloud, feet + height > screen.maxY else { return (feet, 0) }
        if feet - (height - 140) >= screen.minY { return (feet, height) }
        return (max(screen.minY, screen.maxY - height), 0)
    }

    private var screensWere: [UInt32: NSRect] = [:]
    func screensChanged() {
        model.watchSharing(now: Date())
        model.desktopChanged(screens: true)
        errands?.resumeDrawing()
        model.endChase(); model.stopHiding()
        let now = Self.displays, was = anchor
        anchor = Self.rescued(Self.followed(anchor, was: screensWere, now: now), screens: Self.screens)
        screensWere = now
        if anchor != was && !Model.underTest { UserDefaults.standard.set([anchor.x, anchor.y], forKey: "mascotAt") }      // where it is now
        place()
    }

    // A click on a card gives the cloud the keyboard. Once nothing in it needs typing, it goes back.
    func releaseKeyboard() {
        guard panel.isKeyWindow, !model.typing, model.questions.isEmpty else { return }
        giveKeyboardBack()
    }

    // The user went to another desktop: the mascot comes along, starting its arrival before it is drawn there. Knowing
    // which way they went (step: 1 to the right, -1 to the left), it walks in from beyond the edge on the side of the
    // desktop it left (its body showing from the edge), just into the room, and stays there (always; "just enter the
    // room and wait"). Not knowing, or where it may not walk (a scene playing, Reduce motion), it appears where it stands.
    // It walks only when nothing else moves it or shows (another walk, a card, a request at work, hearing, its voice);
    // a conversation open and waiting for the next words doesn't hold it; a second
    // switch on the way starts again at the new edge; cut short (a request, quitting), it is in the room at once, never
    // left beyond the edge; a drag or a game keeps it where they put it.
    private var lastSpace: UInt64 = 0, lastSpaces: [String: UInt64] = [:], followRun = 0, following = false
    static let enterPace = 300.0             // points a second: it walks in, not runs across
    // What walks it about (the app's start; the window tests, which don't start the whole app).
    func makeErrands() {
        guard errands == nil else { return }
        errands = Errands(model: model, anchor: { [unowned self] in anchor }, move: { [unowned self] in anchor = $0; place() })
        // walk's nil means it goes: not to be mistaken for no walker at all (`errands?.walk(…) ?? …` was, so every hide
        // was answered "the app is not up yet" while it walked and hid anyway).
        model.archiveWalker = errands
        model.walkTo = { [unowned self] at, done in
            guard let errands else { return "the app is not up yet" }
            return errands.walk(to: at, then: done)
        }
    }
    // Where it starts (half its body past the screen's edge, cut off by it: still on this screen, never on a neighbour)
    // and stops (just inside the visible part, with room for its cloud), at the height it stood.
    static func entering(from step: Int, screen whole: NSRect, visible: NSRect, height y: Double) -> (from: NSPoint, to: NSPoint) {
        let inside = (mascotFrame + margin) / 2
        return step > 0 ? (NSPoint(x: whole.minX + 1, y: y), NSPoint(x: visible.minX + inside, y: y))
                        : (NSPoint(x: whole.maxX - 1, y: y), NSPoint(x: visible.maxX - inside, y: y))
    }
    func followToDesktop(step: Int? = nil) {
        guard model.hiding == nil, model.chase == nil else { return }       // a game moves the windows itself
        guard !model.buddyHidden else { return }                              // the shared screen is the user's: it stays away
        panel.alphaValue = 0                    // nothing of the old pose is seen
        // Why it can't walk in, by name, for the debug log; nil: it walks.
        let held: String? = step == nil ? "which way unknown" : errands == nil ? "no walker" : model.hidingSoon ? "walking to hide" : model.showsCloud ? "cloud open"
            : model.busy ? "working" : model.listening || model.holding || model.transcribing ? "listening" : model.speaking ? "speaking"
            : !(errands!.idle || following) ? "another walk" : errands!.whyStays(asked: true) ?? (Self.screen(nearest: anchor) == nil ? "no screen" : nil)
        model.record(["event": "desktop", "kind": held == nil ? "walks in" : "appears", "why": held ?? (step! > 0 ? "from the left" : "from the right")])
        if held == nil, let step, let errands, let screen = Self.screen(nearest: anchor) {
            let way = Self.entering(from: step, screen: screen.frame, visible: screen.visibleFrame, height: anchor.y)
            followRun += 1; following = true; anchor = way.from; place()
            let run = followRun                   // a newer walk replaces this one: its end is not this one's
            _ = errands.walk(to: way.to, pace: Self.enterPace) { [weak self] there in
                guard let self, self.followRun == run else { return }
                self.following = false
                if !there, !self.model.dragging, self.model.hiding == nil, self.model.chase == nil { self.anchor = way.to; self.place() }
            }
        } else { model.arrive() }
        let hadKeyboard = panel.isKeyWindow
        panel.orderOut(nil)
        panel.orderFrontRegardless()
        if hadKeyboard || model.typing { panel.makeKey() }
        // Once the arrival's first frame is drawn, it shows again.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in self?.panel.alphaValue = 1 }
    }

    // The app that had the keyboard before the line or a card took it.
    private var frontBefore: NSRunningApplication?
    private func rememberFront() {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { frontBefore = front }
    }

    // The keyboard goes back to that app. Hiding and showing the window would do it too, but the mascot
    // would blink out for a moment: that is only the fallback.
    private func giveKeyboardBack() {
        guard panel.isKeyWindow else { return }
        if let app = frontBefore ?? NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier, !app.isTerminated {
            app.activate()
            panel.resignKey()
            // Activating takes a moment; only if the keyboard is still here then, the fallback.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self, !self.model.buddyHidden, self.panel.isKeyWindow, !self.model.typing else { return }
                self.panel.orderOut(nil); self.panel.orderFrontRegardless()
            }
            return
        }
        panel.orderOut(nil); if !model.buddyHidden { panel.orderFrontRegardless() }
    }

    private func rest() {
        model.screensAsleep = asleep || locked
        if !Model.underTest, TimeBook.shared.enabled { TimeBook.shared.boundary() }
        model.desktopAvailabilityChanged(now: Date())
        KeyPoll.shared.paused = asleep || locked
    }

    // Puts the creature and its cloud where the mascot stays exactly where it is, on the layer of its screen. The
    // layer itself moves only when the creature goes to another screen.
    // While tracing its feet may be below the edge of the screen it draws on.
    var standsOn: NSScreen? { model.tracingDisplay.flatMap { frame in NSScreen.screens.first { $0.frame == frame } } ?? Self.screen(nearest: anchor) }
    func place() {
        let display = standsOn
        let screen = display?.visibleFrame ?? .zero, whole = display?.frame ?? .zero
        let half = (cloudWidth + margin) / 2
        let side: HorizontalAlignment = anchor.x + half > screen.maxX ? .trailing : anchor.x - half < screen.minX ? .leading : .center
        if placement.side != side { placement.side = side }
        let edge = (mascotFrame + margin) / 2
        let x = side == .center ? anchor.x - size.width / 2 : side == .leading ? anchor.x - edge : anchor.x + edge - size.width
        // During a stroke the speech bubble may extend above the screen. Keep the pencil on the ink.
        let (bottom, drop) = model.tracingPose == nil
            ? Self.layout(for: anchor, height: size.height, cloud: model.showsCloud, screen: screen) : (anchor.y, 0.0)
        if placement.cloudDrop != drop { placement.cloudDrop = drop }
        content = NSRect(x: x, y: bottom, width: size.width, height: size.height)
        if panel.frame != whole { panel.setFrame(whole, display: true) }
        let origin = CGPoint(x: content.minX - whole.minX, y: whole.maxY - content.maxY)
        if placement.origin != origin { placement.origin = origin }
        passClicks(pointer: NSEvent.mouseLocation)
    }

    func drag(_ ended: Bool) {
        if ended {
            if dragStart != nil && !Model.underTest { UserDefaults.standard.set([anchor.x, anchor.y], forKey: "mascotAt") }
            dragStart = nil; model.dragging = false; errands?.resumeDrawing(); shake.reset(); return
        }
        let mouse = NSEvent.mouseLocation
        if shake.feed(x: mouse.x, time: ProcessInfo.processInfo.systemUptime) { model.shaken() }
        guard let start = dragStart else { dragStart = (mouse, anchor); model.dragging = true; errands?.pause(); return }
        anchor = NSPoint(x: start.anchor.x + mouse.x - start.mouse.x, y: start.anchor.y + mouse.y - start.mouse.y)
        place()
    }
}

// MARK: - Entry point

@main struct Main {
    @MainActor static func main() {
        #if SELFTEST
        SelfTests.isolateProfile()
        #endif
        do { try Setup.prepareProfile(at: Setup.userFolder) }
        catch {
            let alert = NSAlert(error: error)
            alert.messageText = Language.pick("Buddy couldn’t open its personal folder", "Не вдалося відкрити особисту папку Buddy")
            alert.informativeText = Setup.userFolder.path + "\n" + error.localizedDescription
            alert.runModal()
            exit(1)
        }
        Prefs.register()
        #if SELFTEST
        SelfTests.run(CommandLine.arguments)        // only in a test copy (sh build.sh <folder>, as check.sh makes)
        #endif
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}
