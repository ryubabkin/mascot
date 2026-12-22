// Hiding: the creature "hides" behind the edge of a window or of the screen: only the part that sticks
// out is drawn. Window outlines alone are read (no screenshot, no titles or contents). With "look at the screen" on,
// it may also hide behind lines in the picture: ScreenEdges.swift. Where it hides is the assistant's to name
// (Model+HideSeek.swift). All rectangles here count from the top left of the main screen, as the window server does.
import SwiftUI
import AppKit

struct Win: Equatable {
    let id: Int
    let frame: CGRect
    var pid: Int32 = 0          // its app's process, to tell whether that app is kept private (Desktop.swift)
    var owner = ""              // its app's name, as the window server gives it; never its title
}

extension NSScreen {
    // The top of the main screen: the window server counts from there, AppKit from the bottom.
    static var top: CGFloat { screens.first?.frame.maxY ?? 0 }
}

enum WindowList {
    // The window server's own rows, front to back: every window on screen but the desktop's, or one window wherever it is.
    static func rows(_ id: CGWindowID? = nil) -> [[String: Any]] {
        CGWindowListCopyWindowInfo(id == nil ? [.optionOnScreenOnly, .excludeDesktopElements] : .optionIncludingWindow, id ?? kCGNullWindowID) as? [[String: Any]] ?? []
    }

    // Ordinary windows of other apps that are on screen, front to back. Only numbers, outlines and whose they are
    // are read, never titles or what is in them (none of it needs Screen Recording access).
    static func current() -> [Win] {
        return rows().compactMap { info in
            guard info[kCGWindowLayer as String] as? Int == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.05,
                  info[kCGWindowOwnerPID as String] as? Int32 != ProcessInfo.processInfo.processIdentifier,
                  let id = info[kCGWindowNumber as String] as? Int,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds), frame.width >= 40, frame.height >= 40 else { return nil }
            return Win(id: id, frame: frame, pid: info[kCGWindowOwnerPID as String] as? Int32 ?? 0, owner: info[kCGWindowOwnerName as String] as? String ?? "")
        }
    }

    // Still there, even if on another desktop or minimised?
    static func exists(_ id: Int) -> Bool {
        return !rows(CGWindowID(id)).isEmpty
    }

    // The usable area of each screen (without the menu bar and the Dock).
    @MainActor static func screens() -> [CGRect] {
        return NSScreen.screens.map { flip($0.visibleFrame, NSScreen.top) }
    }

    static func flip(_ r: CGRect, _ top: CGFloat) -> CGRect { CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height) }
}

// Which part of the mascot sticks out, named by what is seen.
enum PeekPart: CaseIterable {
    case head          // above an edge: the top of the head, eyes and two hands
    case legs          // below an edge
    case rightSide     // to the right of an edge: one eye and an arm
    case leftSide

    // Where the creature itself is in its 160 x 180 drawing: its idle picture, measured when a game of hiding begins, so
    // the piece that shows is cut from this character's own head, feet or side (the pieces were fixed to the
    // octopus's shape). "standard" is the shape they were made for, and what is used until a picture is there.
    static let standard = CGRect(x: 8, y: 78, width: 144, height: 82)
    nonisolated(unsafe) static var body = standard
    static func measure(_ shapes: [Film.Shape]) -> CGRect {
        var r = CGRect.null
        for s in shapes {
            switch s.kind {
            case .rect, .oval: r = r.union(s.box)
            case .line: for p in s.points { r = r.union(CGRect(origin: p, size: .zero)) }
            case .shadow: break
            }
        }
        guard !r.isNull else { return standard }
        let v = CGRect(x: 8 + r.minX * 9, y: 78 + r.minY * 9, width: r.width * 9, height: r.height * 9).intersection(CGRect(x: 0, y: 0, width: 160, height: 180))
        return v.isNull || v.width < 20 || v.height < 20 ? standard : v
    }
    // The piece of the mascot's 160 x 180 drawing that shows: just a little. "more" is the bigger hint
    // given late in a game. The same share of the creature, whatever its shape.
    func crop(more: Bool, body: CGRect = PeekPart.body) -> CGRect {
        let s = PeekPart.standard, f = cropOfStandard(more: more)
        return CGRect(x: body.minX + (f.minX - s.minX) / s.width * body.width, y: body.minY + (f.minY - s.minY) / s.height * body.height,
                      width: f.width / s.width * body.width, height: f.height / s.height * body.height)
    }
    private func cropOfStandard(more: Bool) -> CGRect {
        switch self {
        case .head: return more ? CGRect(x: 8, y: 78, width: 144, height: 38) : CGRect(x: 26, y: 78, width: 108, height: 25)    // the top of the head and eyes
        case .legs: return more ? CGRect(x: 26, y: 135, width: 108, height: 25) : CGRect(x: 95, y: 143, width: 33, height: 17)  // two feet
        case .rightSide: return more ? CGRect(x: 98, y: 78, width: 54, height: 82) : CGRect(x: 105, y: 86, width: 29, height: 38)   // one eye, round the corner
        case .leftSide: return more ? CGRect(x: 8, y: 78, width: 54, height: 82) : CGRect(x: 26, y: 86, width: 29, height: 38)
        }
    }
}

struct Spot: Equatable {
    let part: PeekPart
    let anchor: CGPoint     // the middle of the cut side, on the edge it hides behind
    let host: Win?          // nil: behind the edge of the screen
    var line: ScreenLine? = nil      // hides behind a line seen on the screen, not a window

    // Where the piece goes: right against the edge, outside what it hides behind.
    func frame(more: Bool) -> CGRect {
        let size = part.crop(more: more).size
        switch part {
        case .head: return CGRect(x: anchor.x - size.width / 2, y: anchor.y - size.height, width: size.width, height: size.height)
        case .legs: return CGRect(x: anchor.x - size.width / 2, y: anchor.y, width: size.width, height: size.height)
        case .rightSide: return CGRect(x: anchor.x, y: anchor.y - size.height / 2, width: size.width, height: size.height)
        case .leftSide: return CGRect(x: anchor.x - size.width, y: anchor.y - size.height / 2, width: size.width, height: size.height)
        }
    }

    // The piece plus a thin strip beyond the edge: both must be in view for the trick to work.
    var needsClear: CGRect {
        let r = frame(more: true), strip = 6.0
        switch part {
        case .head: return CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + strip)
        case .legs: return CGRect(x: r.minX, y: r.minY - strip, width: r.width, height: r.height + strip)
        case .rightSide: return CGRect(x: r.minX - strip, y: r.minY, width: r.width + strip, height: r.height)
        case .leftSide: return CGRect(x: r.minX, y: r.minY, width: r.width + strip, height: r.height)
        }
    }
}

enum HidingPlaces {
    static let along = [0.12, 0.3, 0.5, 0.7, 0.88]     // how far along an edge to try

    static func covered(_ area: CGRect, by windows: [Win]) -> Bool {
        windows.contains { let o = $0.frame.intersection(area); return !o.isNull && o.width > 0.5 && o.height > 0.5 }
    }

    // Edges of windows that are in view. "windows" is ordered front to back.
    static func behindWindows(_ windows: [Win], screens: [CGRect]) -> [Spot] {
        var out: [Spot] = []
        for (i, w) in windows.enumerated() where w.frame.width >= 220 && w.frame.height >= 150 {
            let front = Array(windows[..<i]), f = w.frame
            for part in PeekPart.allCases {
                let size = part.crop(more: true).size
                for k in along {
                    let anchor: CGPoint
                    switch part {
                    case .head, .legs: anchor = CGPoint(x: f.minX + size.width / 2 + 12 + (f.width - size.width - 24) * k, y: part == .head ? f.minY : f.maxY)
                    case .rightSide, .leftSide: anchor = CGPoint(x: part == .rightSide ? f.maxX : f.minX, y: f.minY + size.height / 2 + 14 + (f.height - size.height - 28) * k)
                    }
                    let spot = Spot(part: part, anchor: anchor, host: w)
                    if screens.contains(where: { $0.contains(spot.frame(more: true)) }) && !covered(spot.needsClear, by: front) { out.append(spot) }
                }
            }
        }
        return out
    }

    // Peeking in from the sides of the screen, or up from the bottom (above the Dock).
    static func behindScreen(_ screens: [CGRect]) -> [Spot] {
        let spots = screens.flatMap { s in
            [0.15, 0.35, 0.55, 0.75].flatMap { k in
                [Spot(part: .rightSide, anchor: CGPoint(x: s.minX, y: s.minY + s.height * k), host: nil),
                 Spot(part: .leftSide, anchor: CGPoint(x: s.maxX, y: s.minY + s.height * k), host: nil),
                 Spot(part: .head, anchor: CGPoint(x: s.minX + s.width * k, y: s.maxY), host: nil)]
            }
        }
        return spots.map { Spot(part: $0.part, anchor: $0.anchor, host: nil) }
    }

    enum Sight: Equatable { case shown, covered, caught }

    // What became of the hiding place: its window moved or closed (caught), or something is over it now.
    static func check(_ spot: Spot, windows: [Win], stillExists: (Int) -> Bool) -> Sight {
        guard let host = spot.host else { return .shown }
        guard let i = windows.firstIndex(where: { $0.id == host.id }) else { return stillExists(host.id) ? .covered : .caught }
        let now = windows[i].frame
        let moved = [now.minX - host.frame.minX, now.minY - host.frame.minY, now.width - host.frame.width, now.height - host.frame.height].contains { abs($0) > 4 }
        if moved { return .caught }
        return covered(spot.needsClear, by: Array(windows[..<i])) ? .covered : .shown
    }
}

// Where it hides and since when (Model.hiding); nil while it isn't hiding.
struct Hiding: Equatable {
    var spot: Spot
    var more = false            // a peek: more of it shows
    var words: String           // where, as the assistant is told: "behind \"Safari\", at its left side"
    var tellAfter: Double?      // the seconds the assistant chose, after which it is told it is still hidden; nil once told
    var tellFrom: Date?         // counted from here when set again while hidden; else from when it was hidden
    var since: Date             // it began to sink out of sight
    var hiddenAt: Date?         // out of sight: only the peek shows
    static let sinking = 0.9    // the length of its hiding scene, in which it sinks out of sight
}

extension Spot {
    // Where the creature stands to hide there (its bottom centre): where its whole drawing would be, so the piece that
    // shows is the part of it that sticks out. Its feet are 160 points down its 160 x 180 drawing, in the middle.
    var standing: CGPoint {
        let f = frame(more: false), c = part.crop(more: false)
        return CGPoint(x: f.minX - c.minX + 80, y: f.minY - c.minY + 160)
    }
    // Which side of what it hides behind (a window's outline, or a screen) it peeks out from.
    func side(of box: CGRect) -> String {
        let d = [("left", abs(anchor.x - box.minX)), ("right", abs(anchor.x - box.maxX)), ("top", abs(anchor.y - box.minY)), ("bottom", abs(anchor.y - box.maxY))]
        return d.min { $0.1 < $1.1 }?.0 ?? "bottom"
    }
}

// What is on screen while it hides.
struct Peek: Equatable {
    var spot: Spot
    var more = false
    var covered = false
    var since: Date
}

struct PeekView: View {
    let peek: Peek
    var found: () -> Void

    var body: some View {
        let crop = peek.spot.part.crop(more: peek.more)
        TimelineView(.animation(minimumInterval: 1.0 / 12)) { t in
            let duck = Self.duck(at: t.date.timeIntervalSince(peek.since))
            let depth = (peek.spot.part == .head || peek.spot.part == .legs ? crop.height : crop.width) * duck
            Creature(mood: .idle, time: t.date.timeIntervalSinceReferenceDate, shadow: false)
                .offset(x: -crop.minX + (peek.spot.part == .rightSide ? -depth : peek.spot.part == .leftSide ? depth : 0),
                        y: -crop.minY + (peek.spot.part == .head ? depth : peek.spot.part == .legs ? -depth : 0))
                .frame(width: crop.width, height: crop.height, alignment: .topLeading)
                .clipped()
        }
        .background(Color.black.opacity(0.01))     // so the whole small piece can be clicked, not just its pixels
        .contentShape(Rectangle())
        .onTapGesture { found() }
    }

    // Every few seconds it ducks partly out of sight and comes back: the giveaway.
    static func duck(at seconds: Double) -> Double {
        let t = seconds.truncatingRemainder(dividingBy: 6)
        guard seconds > 3, t < 0.9 else { return 0 }
        return [0.2, 0.45, 0.6, 0.45, 0.2][min(4, Int(t / 0.18))]
    }
}
