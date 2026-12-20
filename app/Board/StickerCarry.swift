// A sticker carried and written: a board tool's change is acted out
// with the note itself. A new sticker comes blank in the creature's hands, is put in its place and written on while it
// plays the act's scene; a changed one is written over (carried first to its new column when it moved); a removed one
// is picked up and carried to the screen's edge, fading as it goes. However the errand ends (done, cut short, a newer
// act), the note ends as the board has it. Not able to act (Reduce motion, hiding, nobody at the Mac), it just shows.
import AppKit

@MainActor final class StickerCarry {
    enum Kind: String { case added, changed, moved, removed }
    let id: String, kind: Kind
    let change: BoardWall.Change
    private let board: BoardWall, token: Int, behind: Bool      // behind: another errand on this note has it now
    private let screen: (NSRect) -> NSRect           // the visible part of the screen a frame is on
    private let stands: () -> (NSPoint, Int)          // where the creature stands now, and which way it faces
    var onContact: (([String: Any]) -> Void)?
    private var contact = ContactCheck()
    private(set) var completed = false
    private var done = false, fadeFrom: NSPoint?
    private weak var clip: NSView?

    static let held = 0.35                            // its size in the creature's hands, of the note's own
    static let lift = 0.3                             // seconds to pick it up or put it down

    init(id: String, change: BoardWall.Change, board: BoardWall, screen: @escaping (NSRect) -> NSRect, stands: @escaping () -> (NSPoint, Int)) {
        self.id = id; self.change = change; self.board = board; self.screen = screen; self.stands = stands
        kind = change.to == nil ? .removed : change.from == nil ? .added : Self.near(change.from!, change.to!) ? .changed : .moved
        behind = board.carried[id] != nil
        token = board.carry(id)     // from now its moves are the creature's, not the user's dragging
    }
    // Windows sit on whole points: a place a fraction away is the same place.
    static func near(_ a: NSRect, _ b: NSRect) -> Bool { abs(a.minX - b.minX) < 1 && abs(a.minY - b.minY) < 1 }

    // Where its hands are, for a note held: in front of it, the way it faces, at its middle.
    static func held(at anchor: NSPoint, facing dir: Int) -> NSRect {
        let size = NSSize(width: BoardWall.window.width * held, height: BoardWall.window.height * held)
        return NSRect(x: anchor.x + Double(dir) * 34 - size.width / 2, y: anchor.y + 30, width: size.width, height: size.height)
    }
    // Where it takes a removed note: just inside the nearer side of the screen, at the height it stands.
    static func away(from note: NSRect, on screen: NSRect) -> NSPoint {
        let inside = (mascotFrame + margin) / 2
        return NSPoint(x: note.midX < screen.midX ? screen.minX + inside : screen.maxX - inside, y: max(screen.minY, note.minY + 6))
    }

    // The acts for the errand; the last plays the act's scene (the writing). How long the writing shows is `writing`.
    func acts(scene: String, seconds: Double?, writing: Double) -> [Errands.Act] {
        // Use the same screen snapshot as the board. A note on a disconnected
        // display, or one entirely behind system UI, has no reachable grip.
        for note in [change.from, change.to].compactMap({ $0 }) {
            let visible = screen(note).intersection(note)
            guard visible.width >= 1, visible.height >= 1 else { return [] }
        }
        let pickUp: () -> Void = { [weak self] in self?.lift() }
        let follow: (NSPoint, Int) -> Void = { [weak self] at, dir in self?.follow(at, dir) }
        let write = Errands.Writing(seconds: writing, frame: { [weak self] in
            guard let self, !self.done, BoardWall.shown else { return nil }
            return self.change.panel.frame
        }, reveal: { [weak self] x in self?.reveal(to: x) })
        switch kind {
        case .added, .moved, .changed:
            guard let target = change.to else { return [] }
            let carried = kind != .changed
            var steps: [Errands.Act] = []
            if kind == .moved, let from = change.from {
                steps.append(.init(at: Errands.beside(from, on: screen(from)), scene: "", seconds: 0, arrived: pickUp, linger: Self.lift))
            }
            steps.append(.init(at: Errands.beside(target, on: screen(target)), scene: scene, seconds: seconds,
                               carrying: carried ? follow : nil, arrived: { [weak self] in
                                   if carried { self?.putDown() } else { self?.prepareWriting() }
                               }, linger: carried ? Self.lift : 0, writing: write))
            return steps
        case .removed:
            let from = change.from!
            return [.init(at: Errands.beside(from, on: screen(from)), scene: "", seconds: 0, arrived: pickUp, linger: Self.lift),
                    .init(at: Self.away(from: from, on: screen(from)), scene: "", seconds: 0,
                          carrying: { [weak self] at, dir in self?.follow(at, dir, fading: true) }, arrived: { [weak self] in self?.completed = true; self?.finish() })]
        }
    }

    // Waiting its turn behind other stickers: a changed or moved one shows as it was (acts() did that),
    // a removed one stays up, and a new one isn't there yet.
    // One behind another errand on the same note leaves it to that errand until its own turn.
    func wait() {
        guard !behind, !done else { return }
        switch kind {
        case .added: change.panel.orderOut(nil)
        case .changed: showBefore(at: change.to!)
        case .moved: showBefore(at: change.from!)
        case .removed: break
        }
    }
    // Its turn: the note as it was, where it was (moved), up to be carried away (removed), or blank in its hands (new).
    func begin() {
        guard !done else { return }
        switch kind {
        case .added:
            guard BoardWall.shown else { return }
            let (at, dir) = stands()
            change.panel.contentView = change.before; raise(); change.panel.setFrame(Self.held(at: at, facing: dir), display: true); change.panel.orderFront(nil)
        case .changed: showBefore(at: change.to!, up: true)
        case .moved: showBefore(at: change.from!, up: true)
        case .removed: change.panel.alphaValue = 1; raise(); change.panel.orderFront(nil)
        }
    }
    // As it was, full size where it was (another errand may have left it in hand): on the desktop while it waits its turn,
    // above the other windows during its own act, so a covered note is seen being written or carried; finish() puts it back.
    private func showBefore(at frame: NSRect, up: Bool = false) {
        change.panel.contentView = change.before; change.panel.alphaValue = 1; up ? raise() : lower()
        change.panel.setFrame(frame, display: true); change.panel.orderFront(nil)
    }

    private func raise() { change.panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1) }
    private func lower() { change.panel.level = BoardWall.level }
    private func lift() {
        guard !done, BoardWall.shown else { return finish() }
        raise(); change.panel.orderFront(nil)
        let (at, dir) = stands()
        NSAnimationContext.runAnimationGroup { $0.duration = Self.lift * 0.8; change.panel.animator().setFrame(Self.held(at: at, facing: dir), display: true) }
    }
    private func follow(_ at: NSPoint, _ dir: Int, fading: Bool = false) {
        guard !done, kind != .changed else { return }
        guard BoardWall.shown else { return finish() }          // the board hid meanwhile (a shared screen)
        let expected = Self.held(at: at, facing: dir)
        change.panel.setFrame(expected, display: true)
        if onContact != nil {
            // AppKit rounds each window coordinate independently. Retain the
            // Euclidean gap but judge alignment by the board's per-axis rule.
            let actual = change.panel.frame
            contact.sample(actual.origin, expected.origin, aligned: Self.near(actual, expected))
        }
        if fading, let from = change.from {
            let start = fadeFrom ?? at, end = Self.away(from: from, on: screen(from)); fadeFrom = start
            let whole = max(1, abs(end.x - start.x)), left = abs(end.x - at.x)
            change.panel.alphaValue = max(0, min(1, left / whole))
        }
    }
    private func putDown() {
        guard !done, BoardWall.shown, let to = change.to else { return finish() }
        NSAnimationContext.runAnimationGroup({ $0.duration = Self.lift * 0.8; change.panel.animator().setFrame(to, display: true) },
                                             completionHandler: { [weak self] in MainActor.assumeIsolated { guard let self, !self.done else { return }; self.prepareWriting() } })
    }
    // The writing: the new picture shows from the left as the old one (or the blank paper) gives way, over the scene.
    private func prepareWriting() {
        guard !done, let before = change.before, let after = change.after else { return finish() }
        let size = BoardWall.window, box = NSView(frame: NSRect(origin: .zero, size: size)), clip = NSView(frame: box.bounds)
        change.panel.contentView = NSView(); before.removeFromSuperview(); after.removeFromSuperview()
        after.frame = box.bounds; before.frame = box.bounds
        clip.wantsLayer = true; clip.layer?.masksToBounds = true
        box.addSubview(after); clip.addSubview(before); box.addSubview(clip)
        change.panel.contentView = box
        self.clip = clip
    }
    // The tip is in screen coordinates. A stalled or lifted pen reveals nothing.
    private func reveal(to x: CGFloat) {
        guard !done, let clip, let before = change.before else { return }
        let width = change.panel.frame.width
        let offset = max(0, min(width, x - change.panel.frame.minX))
        clip.frame = NSRect(x: offset, y: 0, width: width - offset, height: BoardWall.window.height)
        before.frame.origin.x = -offset
        if width > 0 && offset >= width - 0.01 { completed = true }
    }
    // Release the actual note on interruption.
    func ended() { finish() }
    // However it ends: the note as the board has it now, where the board has it (a removed one gone).
    func finish() {
        guard !done else { return }
        if let report = contact.report(.sticker) { onContact?(report) }
        done = true; clip = nil
        change.panel.alphaValue = 1; lower()
        if kind == .removed, board.carried[id]?.count ?? 0 <= 1 { change.panel.orderOut(nil) }      // not from another errand's hands
        board.release(id, token: token, panel: change.panel)
    }
}
