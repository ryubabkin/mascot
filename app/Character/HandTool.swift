import SwiftUI

// The tool travels with the character. Its stored position is a pocket on
// either side of the body, never a location or control on a particular Space.
enum HandTool: String, CaseIterable {
    case pencil, hand

    func pocket(_ owner: String, defaults: UserDefaults = .standard) -> Bool {
        self == .pencil && defaults.bool(forKey: "toolPocket.\(owner).\(rawValue)")
    }
    func stow(_ owner: String, left: Bool, defaults: UserDefaults = .standard) {
        guard self == .pencil else { return }
        defaults.set(left, forKey: "toolPocket.\(owner).\(rawValue)")
    }

    // Film coordinates are in nine-point cells from the top left. AppKit
    // positions are in points from the bottom centre of the body.
    static func grid(_ p: CGPoint) -> CGPoint { CGPoint(x: 8 + p.x / 9, y: (102 - p.y) / 9) }

    struct Aim {
        let at: CGPoint, contact: CGPoint, mirrored: Bool
        init?(target: CGRect, display: CGRect, left: Bool) {
            let hit = target.intersection(display)
            guard !hit.isEmpty, display.width >= 320, display.height >= 160 else { return nil }
            contact = CGPoint(x: hit.midX, y: hit.midY)
            mirrored = hit.midX < display.minX + 160 || (left && hit.midX <= display.maxX - 160)
            at = CGPoint(x: hit.midX + (mirrored ? 76 : -76),
                         y: min(display.maxY - 120, max(display.minY, hit.midY - 80)))
        }
        func stance(for hand: CGPoint) -> CGPoint {
            CGPoint(x: contact.x + (mirrored ? abs(hand.x) : -abs(hand.x)), y: contact.y - hand.y)
        }
    }

    // A compact tool in transit, drawn on the same canvas as the running body.
    func carried(left: Bool) -> [Film.Shape] {
        let x = left ? 2.0 : 13.25
        guard self == .pencil else { return [] }
        let colour = Color(red: 0.98, green: 0.78, blue: 0.25)
        return [
            .init(kind: .rect, box: CGRect(x: x, y: 2, width: 0.7, height: 3.5), colour: Color(white: 0.18)),
            .init(kind: .rect, box: CGRect(x: x + 0.12, y: 2, width: 0.46, height: 2.7), colour: colour),
            .init(kind: .rect, box: CGRect(x: x - 0.1, y: 1.5, width: 0.9, height: 0.7), colour: .pink)
        ]
    }

}

extension Film {
    // Reuse the drawing stance without its pencil. Only remove a known pencil
    // and require visible body artwork at its grip before claiming contact.
    @MainActor var pointingHand: (body: [Shape], point: CGPoint)? {
        guard let tip = contactTip else { return nil }
        let frame = frames[0], pen = Array(frame.suffix(6)), end = HandTool.grid(tip)
        guard pen.count == 6,
              pen.allSatisfy({ $0.kind == .rect && $0.box.width <= 1 && $0.box.height <= 1 }),
              pen[0].colour == Self.colour("#f28c99"),
              pen[1...4].allSatisfy({ $0.colour == Self.colour("#fac740") }),
              pen[5].colour == Self.colour("#404047"),
              hypot(pen[5].box.midX - end.x, pen[5].box.midY - end.y) < 0.05 else { return nil }
        let body = Array(frame.dropLast(6)), grip = pen[1].box
        let near = grip.insetBy(dx: -1, dy: -1)
        guard let hand = body.filter({ $0.kind == .rect && $0.amount > 0 && $0.box.intersects(near) })
            .max(by: { tip.x < 0 ? $0.box.minX > $1.box.minX : $0.box.maxX < $1.box.maxX }) else { return nil }
        // Outer edge of the hand (or muzzle for characters holding the pen there).
        let y = hand.box.intersection(near).midY
        let outside = tip.x < 0 ? hand.box.minX : hand.box.maxX
        return (body, CGPoint(x: (outside - 8) * 9, y: 102 - y * 9))
    }
    // What it points and erases with: the bare hand, or where no pencil can be taken out of the picture (a character
    // draws it its own way), the pencil as it holds it, at the pencil's own point.
    @MainActor var workingHand: (body: [Shape], point: CGPoint)? {
        pointingHand ?? contactTip.map { (frames[0], $0) }
    }
}

// The first four stride frames are two alternating steps looking left, then right.
// Count actual travel, excluding jumps when the pen is lifted or changes sides.
struct DrawingSteps {
    private var distance = 0.0
    private var direction = 1
    mutating func advance(from start: CGPoint, to end: CGPoint, mirrored: Bool) -> Int {
        let dx = end.x - start.x
        if abs(dx) > 0.01 { direction = dx < 0 ? -1 : 1 }
        distance += hypot(dx, end.y - start.y)
        let localLeft = (direction < 0) != mirrored
        return (localLeft ? 0 : 2) + Int(distance / 72) % 2
    }

    private var frames: [[Film.Shape]]?
    private var checked = false

    // Use the actual displacement. A blocked move keeps the feet still too.
    @MainActor mutating func follow(_ model: Model, grip: Film, from start: CGPoint, to end: CGPoint, mirrored: Bool, erasing: Bool) {
        guard start != end else { return }
        if !checked, let steps = model.pencilSteps() {
            checked = true
            frames = Self.poses(steps, grip: grip, erasing: erasing)
        }
        guard let frames else { return }
        let pose = frames[advance(from: start, to: end, mirrored: mirrored)]
        if model.tracingPose != pose { model.heldTool?.pose = pose }
    }

    // Keep only frames whose nib exactly matches the measured grip.
    // Unknown grips keep the original contact pose.
    @MainActor static func poses(_ steps: Film?, grip: Film, erasing: Bool) -> [[Film.Shape]]? {
        guard let steps, steps.frames.count >= 4, let tip = grip.contactTip else { return nil }
        let poses = steps.frames.prefix(4), point = HandTool.grid(tip)
        guard let nib = grip.frames[0].first(where: {
            ($0.kind == .rect || $0.kind == .oval) && $0.box.width <= 1 && $0.box.height <= 1 &&
            abs($0.box.midX - point.x) < 0.05 && abs($0.box.midY - point.y) < 0.05
        }), poses.allSatisfy({ $0.contains(nib) }) else { return nil }
        // Without a pencil pointingHand can take out, it erases with the pencil in its hand (workingHand).
        if !erasing || grip.pointingHand == nil { return Array(poses) }
        let pencil = grip.frames[0].suffix(6)
        guard poses.allSatisfy({ $0.count > 6 && $0.suffix(6).elementsEqual(pencil) }) else { return nil }
        return poses.map { Array($0.dropLast(6)) }
    }
}

struct HeldTool {
    let kind: HandTool, owner: String, revision: Int, outfit: Outfit
    var left: Bool
    var pose: [Film.Shape]?
    var display: CGRect?
    var tip: CGPoint?

    func contact(at anchor: CGPoint) -> CGPoint? {
        guard pose != nil, let tip else { return nil }
        return CGPoint(x: anchor.x + (left ? -tip.x : tip.x), y: anchor.y + tip.y)
    }

    @MainActor init(_ kind: HandTool, model: Model) {
        self.kind = kind
        owner = CharacterPack.chosen.id
        revision = model.bodyRevision
        outfit = model.outfit
        left = kind.pocket(owner)
    }

    @MainActor func fits(_ model: Model) -> Bool {
        revision == model.bodyRevision && outfit == model.outfit && owner == CharacterPack.chosen.id && !model.buddyHidden
    }
}
