// Hiding places found in what is actually on the screen: any long straight line, such as a divider,
// the side of a panel or a picture's frame, even if nothing solid is there. Off unless switched on,
// as it needs macOS's Screen Recording permission. A picture is taken only during a game, looked at
// here for straight lines, and dropped at once: it is never saved, logged or sent anywhere. All that
// is kept is where the lines are.
import AppKit
import ScreenCaptureKit

// One screen in shades of grey, one dot per point, placed in the same coordinates as windows.
struct ScreenPicture: Sendable {
    let origin: CGPoint
    let width: Int, height: Int
    let pixels: [UInt8]

    subscript(x: Int, y: Int) -> Int { Int(pixels[y * width + x]) }
}

struct ScreenLine: Equatable, Hashable, Sendable {
    let horizontal: Bool
    let at: Int             // y of a horizontal line, x of a vertical one, in screen points
    let from: Int, to: Int  // where it starts and ends along itself
    var length: Int { to - from }
}

enum ScreenEdges {
    static let contrast = 14        // grey levels between the two sides that count as an edge
    static let shortest = 44        // points: shorter than this can't hide anything
    static let gap = 2              // small breaks in a line are bridged
    static let most = 400           // lines kept per screen, the longest first
    static let reach = 2            // dots apart across a line that are compared: a soft edge in a picture (a horizon) counts too

    // Is there a step between the dot and the one `reach` dots before it across a line running this way?
    private static func step(_ p: ScreenPicture, along: Int, across: Int, horizontal: Bool) -> Bool {
        across >= reach && (horizontal ? abs(p[along, across] - p[along, across - reach]) >= contrast : abs(p[across, along] - p[across - reach, along]) >= contrast)
    }

    static func lines(in p: ScreenPicture) -> [ScreenLine] {
        var found: [ScreenLine] = []
        for horizontal in [true, false] {
            let length = horizontal ? p.width : p.height, span = horizontal ? p.height : p.width
            let shiftAlong = Int(horizontal ? p.origin.x : p.origin.y), shiftAcross = Int(horizontal ? p.origin.y : p.origin.x)
            var kept: [ScreenLine] = []
            guard span > 2, length > shortest else { continue }
            for across in 1..<span {
                var start = -1, last = -1
                func close() {
                    if start >= 0 && last - start + 1 >= shortest { kept.append(ScreenLine(horizontal: horizontal, at: across + shiftAcross, from: start + shiftAlong, to: last + 1 + shiftAlong)) }
                    start = -1
                }
                for along in 0..<length where step(p, along: along, across: across, horizontal: horizontal) {
                    if start < 0 || along - last > gap + 1 { close(); start = along }
                    last = along
                }
                close()
            }
            // A thin rule or a soft edge shows as lines a point or two apart: the longest stands for them, put where the
            // picture changes most sharply (comparing dots `reach` apart finds an edge on the row after it as well).
            var single: [ScreenLine] = []
            for line in kept.sorted(by: { $0.length != $1.length ? $0.length > $1.length : $0.at < $1.at }) {
                if single.contains(where: { abs($0.at - line.at) <= 3 && min($0.to, line.to) - max($0.from, line.from) > line.length / 2 }) { continue }
                single.append(line)
                if single.count >= most / 2 { break }
            }
            for line in single.map({ sharpest($0, in: p) }) where !found.contains(line) { found.append(line) }
        }
        return found
    }

    // The row (or column) next to a line where neighbouring dots differ most along it.
    static func sharpest(_ line: ScreenLine, in p: ScreenPicture) -> ScreenLine {
        let shiftAlong = Int(line.horizontal ? p.origin.x : p.origin.y), shiftAcross = Int(line.horizontal ? p.origin.y : p.origin.x)
        let span = line.horizontal ? p.height : p.width
        func change(_ c: Int) -> Int {
            guard c >= 1, c < span else { return -1 }
            return (line.from - shiftAlong..<line.to - shiftAlong).reduce(0) { $0 + (line.horizontal ? abs(p[$1, c] - p[$1, c - 1]) : abs(p[c, $1] - p[c - 1, $1])) }
        }
        let at = line.at - shiftAcross, best = (at - reach + 1...at).max { change($0) < change($1) } ?? at
        return ScreenLine(horizontal: line.horizontal, at: best + shiftAcross, from: line.from, to: line.to)
    }

    // The share of dots in an area that sit on an edge: text and photos are high, plain areas near none.
    static func busyness(_ p: ScreenPicture, _ area: CGRect) -> Double {
        let r = area.offsetBy(dx: -p.origin.x, dy: -p.origin.y).intersection(CGRect(x: 1, y: 1, width: p.width - 1, height: p.height - 1))
        guard !r.isNull, r.width >= 1, r.height >= 1 else { return 1 }
        var edges = 0, looked = 0
        for y in stride(from: Int(r.minY), to: Int(r.maxY), by: 2) {
            for x in stride(from: Int(r.minX), to: Int(r.maxX), by: 2) {
                looked += 1
                if abs(p[x, y] - p[x, y - 1]) >= contrast || abs(p[x, y] - p[x - 1, y]) >= contrast { edges += 1 }
            }
        }
        return looked == 0 ? 1 : Double(edges) / Double(looked)
    }

    static let tooBusy = 0.22       // above this the piece would be lost in clutter, or sit over text (text of 11–16 pt measures 0.33–0.58,
                                    // so 0.3 let a piece partly over text through)

    // How much of the stretch of line a spot hides behind is still there.
    static func stillThere(_ line: ScreenLine, around spot: Spot, in p: ScreenPicture) -> Double {
        let reach = Int((line.horizontal ? spot.frame(more: false).width : spot.frame(more: false).height) / 2)
        let middle = Int(line.horizontal ? spot.anchor.x : spot.anchor.y)
        let shiftAlong = Int(line.horizontal ? p.origin.x : p.origin.y), shiftAcross = Int(line.horizontal ? p.origin.y : p.origin.x)
        let length = line.horizontal ? p.width : p.height, span = line.horizontal ? p.height : p.width
        var there = 0, looked = 0
        for along in (middle - reach)..<(middle + reach) {
            let a = along - shiftAlong
            guard a >= 0, a < length else { continue }
            looked += 1
            if (-2...2).contains(where: { d in let c = line.at - shiftAcross + d; return c >= 1 && c < span && step(p, along: a, across: c, horizontal: line.horizontal) }) { there += 1 }
        }
        return looked == 0 ? 0 : Double(there) / Double(looked)
    }
    static let enoughThere = 0.7

    // Places to peek from: beside a line long enough for the piece, where the piece will be in view.
    static func spots(_ p: ScreenPicture, lines: [ScreenLine], screens: [CGRect]) -> [Spot] {
        var out: [Spot] = []
        for line in lines {
            for part in line.horizontal ? [PeekPart.head, .legs] : [.rightSide, .leftSide] {
                let size = part.crop(more: false).size
                let need = (line.horizontal ? size.width : size.height) + 6
                guard Double(line.length) >= need else { continue }
                let free = Double(line.length) - need
                for k in free < 30 ? [0.5] : HidingPlaces.along {
                    let middle = Double(line.from) + need / 2 + free * k
                    let anchor = line.horizontal ? CGPoint(x: middle, y: Double(line.at)) : CGPoint(x: Double(line.at), y: middle)
                    let spot = Spot(part: part, anchor: anchor, host: nil, line: line)
                    let piece = spot.frame(more: false)
                    // The bigger hint late in the game must fit on the screen too.
                    guard screens.contains(where: { $0.contains(spot.frame(more: true)) }), busyness(p, piece.insetBy(dx: 3, dy: 3)) <= tooBusy else { continue }
                    out.append(spot)
                }
            }
        }
        return out
    }

    // Spots whose line is in a second picture too: nothing that moves, such as a video, makes one.
    static func steady(first: [ScreenPicture], second: [ScreenPicture], screens: [CGRect]) -> [Spot] {
        first.flatMap { picture -> [Spot] in
            guard let later = second.first(where: { $0.origin == picture.origin && $0.width == picture.width && $0.height == picture.height }) else { return [] }
            return spots(picture, lines: lines(in: picture), screens: screens).filter { stillThere($0.line!, around: $0, in: later) >= enoughThere }
        }
    }

    // Whether a spot's line can still be seen, or nil if no picture covers it.
    static func check(_ spot: Spot, in pictures: [ScreenPicture]) -> Bool? {
        guard let line = spot.line,
              let p = pictures.first(where: { CGRect(origin: $0.origin, size: CGSize(width: $0.width, height: $0.height)).contains(spot.anchor) }) else { return nil }
        return stillThere(line, around: spot, in: p) >= enoughThere
    }

    // A line is picked first, then a place along it, so a very long line isn't favoured.
    static func choose<R: RandomNumberGenerator>(_ spots: [Spot], not last: Spot?, using random: inout R) -> Spot? {
        let open = spots.filter { s in last.map { abs($0.anchor.x - s.anchor.x) + abs($0.anchor.y - s.anchor.y) > 80 } ?? true }
        let byLine = Dictionary(grouping: open) { $0.line! }
        let keys = byLine.keys.sorted { ($0.horizontal ? 0 : 1, $0.at, $0.from) < ($1.horizontal ? 0 : 1, $1.at, $1.from) }
        guard let line = keys.randomElement(using: &random) else { return nil }
        return byLine[line]?.randomElement(using: &random)
    }
}

// Taking the pictures.
enum ScreenLook {
    static var chosen: Bool { UserDefaults.standard.bool(forKey: "peekAtScreen") }
    static var allowed: Bool { CGPreflightScreenCaptureAccess() }
    @discardableResult static func ask() -> Bool { CGRequestScreenCaptureAccess() }

    // Every screen, without the assistant's own windows. Nil if it isn't allowed or doesn't work.
    static func pictures() async -> [ScreenPicture]? {
        guard chosen, allowed, let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) else { return nil }
        // Nor those of the apps never pictured: it hides behind nothing of theirs.
        let left = PrivateApps.list
        let mine = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier || PrivateApps.covers($0.bundleIdentifier, in: left) }
        var out: [ScreenPicture] = []
        for display in content.displays {
            guard chosen, allowed else { return nil }
            let setup = SCStreamConfiguration()
            setup.width = display.width; setup.height = display.height; setup.showsCursor = false
            let filter = SCContentFilter(display: display, excludingApplications: mine, exceptingWindows: [])
            guard let image = try? await ScreenWatch.capturing({ try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: setup) }),
                  let picture = grey(image, origin: display.frame.origin, width: display.width, height: display.height) else { continue }
            out.append(picture)
        }
        return out.isEmpty ? nil : out
    }

    static func grey(_ image: CGImage, origin: CGPoint, width: Int, height: Int) -> ScreenPicture? {
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? ScreenPicture(origin: origin, width: width, height: height, pixels: pixels) : nil
    }
}
