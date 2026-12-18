import SwiftUI

// The tool travels with the character. Its stored position is a pocket on
// either side of the body, never a location or control on a particular Space.
enum HandTool: String, CaseIterable {
    case pencil, pointer

    func pocket(_ owner: String, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: "toolPocket.\(owner).\(rawValue)")
    }
    func stow(_ owner: String, left: Bool, defaults: UserDefaults = .standard) {
        defaults.set(left, forKey: "toolPocket.\(owner).\(rawValue)")
    }

    // Film coordinates are in nine-point cells from the top left. AppKit
    // positions are in points from the bottom centre of the body.
    static func grid(_ p: CGPoint) -> CGPoint { CGPoint(x: 8 + p.x / 9, y: (102 - p.y) / 9) }

    struct Aim {
        let at: CGPoint, tip: CGPoint, mirrored: Bool
        init?(target: CGRect, display: CGRect, left: Bool) {
            let hit = target.intersection(display)
            guard !hit.isEmpty, display.width >= 420, display.height >= 180 else { return nil }
            let x = hit.midX, y = hit.midY
            // Choose the side with room for the full body and point to the
            // visible portion of the control, even at the menu bar or Dock.
            mirrored = x < display.minX + 210 || (left && x <= display.maxX - 210)
            let base = min(display.maxY - 160, max(display.minY, y - 80))
            at = CGPoint(x: x + (mirrored ? 126 : -126), y: base)
            tip = CGPoint(x: 126, y: y - base)
        }
    }

    // A compact tool in transit, drawn on the same canvas as the running body.
    func carried(left: Bool) -> [Film.Shape] {
        let x = left ? 2.0 : 13.25
        let colour = self == .pencil ? Color(red: 0.98, green: 0.78, blue: 0.25) : Color(white: 0.83)
        return [
            .init(kind: .rect, box: CGRect(x: x, y: 2, width: 0.7, height: 3.5), colour: Color(white: 0.18)),
            .init(kind: .rect, box: CGRect(x: x + 0.12, y: 2, width: 0.46, height: 2.7), colour: colour),
            .init(kind: .rect, box: CGRect(x: x - 0.1, y: 1.5, width: 0.9, height: 0.7), colour: self == .pencil ? .pink : .red)
        ]
    }

    // Extend a telescoping pointer from the grip the artist has already
    // drawn. The last red pixel and the contact calculation share one tip.
    static func shaft(from grip: CGPoint, to tip: CGPoint, fraction: CGFloat) -> [Film.Shape] {
        let a = grid(grip), b = grid(tip)
        let end = CGPoint(x: a.x + (b.x - a.x) * fraction, y: a.y + (b.y - a.y) * fraction)
        let collar = CGPoint(x: a.x + (end.x - a.x) * 0.24, y: a.y + (end.y - a.y) * 0.24)
        return [
            .init(kind: .line, points: [a, end], colour: Color(white: 0.18), amount: 0.55),
            .init(kind: .line, points: [a, end], colour: Color(white: 0.88), amount: 0.27),
            .init(kind: .line, points: [a, collar], colour: Color(white: 0.21), amount: 0.84),
            .init(kind: .rect, box: CGRect(x: end.x - 0.6, y: end.y - 0.6, width: 1.2, height: 1.2), colour: Color(red: 0.72, green: 0.12, blue: 0.12)),
            .init(kind: .rect, box: CGRect(x: end.x - 0.4, y: end.y - 0.4, width: 0.8, height: 0.8), colour: .red)
        ]
    }
}

extension Film {
    // The shipped pencil and older Claude packs end the clean pose with
    // eraser, four wood pixels and lead. Detach only this exact prop. Other
    // designs keep their art and use the verified contact as a socket.
    @MainActor var pointerGrip: (body: [Shape], point: CGPoint)? {
        guard let tip = contactTip else { return nil }
        let frame = frames[0], pen = Array(frame.suffix(6)), end = HandTool.grid(tip)
        guard pen.count == 6,
              pen.allSatisfy({ $0.kind == .rect && $0.box.width <= 1 && $0.box.height <= 1 }),
              pen[0].colour == Self.colour("#f28c99"),
              pen[1...4].allSatisfy({ $0.colour == Self.colour("#fac740") }),
              pen[5].colour == Self.colour("#404047"),
              hypot(pen[5].box.midX - end.x, pen[5].box.midY - end.y) < 0.05 else { return (frame, tip) }
        let base = pen[1].box
        return (Array(frame.dropLast(6)), CGPoint(x: (base.midX - 8) * 9, y: 102 - base.midY * 9))
    }
}

struct HeldTool {
    let kind: HandTool, owner: String, revision: Int, outfit: Outfit
    var left: Bool
    var pose: [Film.Shape]?
    var display: CGRect?
    var tip: CGPoint?

    @MainActor init(_ kind: HandTool, model: Model) {
        self.kind = kind
        owner = CharacterPack.chosen.id
        revision = model.desktopRevision
        outfit = model.outfit
        left = kind.pocket(owner)
    }

    @MainActor func fits(_ model: Model) -> Bool {
        revision == model.desktopRevision && outfit == model.outfit && owner == CharacterPack.chosen.id && !model.buddyHidden
    }
}
