// A look at the screen, when the user asks and confirms it with a click:
// the whole display they are looking at (the one with the pointer), in colour, without the assistant's
// own windows, at most 1,568 pixels on its longer side. The picture is taken for the approval card, so
// the user sees exactly what will be sent, and goes to a stronger model only after the click. It is
// kept in memory only, never written to disk or logged, and dropped once the look is over.
// With it go the shapes the app can measure exactly (the front app's named controls, the longest straight
// lines), so that marks can be put precisely on them.
import AppKit
import ScreenCaptureKit

struct Look {
    var jpeg: Data
    var preview: NSImage
    var display: CGRect                     // AppKit coordinates (origin bottom left of the main screen)
    var shapes: [[String: Any]]             // for the model: id, what, x0, y0, x1, y1 as fractions
    var rects: [String: CGRect]             // the same, by id, as fractions of the display from its top left
    var window: CGWindowID?                 // the front window looked at: the marks follow it
    var app: String
    var at = Date()

    static let longest = 1568.0

    // Why the last picture could not be taken: nil after one that was, "no access" when macOS refuses Screen Recording,
    // otherwise what failed (macOS's error, no text of the screen). Not every failure is a missing permission.
    @MainActor static var failure: String?
    static let noAccess = "no access"
    static let blank = "blank frame"
    // A solid black capture may still contain the pointer. Reject only
    // near-empty frames, before asking Accessibility for any labels.
    static func blankFrame(_ pixels: [UInt8]) -> Bool {
        var visible = 0
        for level in pixels where level > 5 {
            visible += 1
            if visible > pixels.count / 1000 { return false }
        }
        return true
    }

    // Where the pointer is: that display, captured. Nil without Screen Recording access or on failure (see failure).
    @MainActor static func take(only target: PrivateWindow? = nil) async -> Look? {
        failure = nil
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { screen in
            if let target { return screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID == target.display }
            return screen.frame.contains(pointer)
        }) ?? NSScreen.main,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { failure = "no display under the pointer"; return nil }
        guard ScreenLook.allowed else { failure = noAccess; return nil }
        let content: SCShareableContent
        do { content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) }
        catch { failure = Self.said(error); return nil }
        guard let display = content.displays.first(where: { $0.displayID == number }) else { failure = "the display was not found"; return nil }
        // Its own windows and those of the apps never pictured are left out.
        let hidden = PrivateApps.list
        let mine = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier || PrivateApps.covers($0.bundleIdentifier, in: hidden) }
        let scale = min(1, longest / Double(max(display.width, display.height)))
        let setup = SCStreamConfiguration()
        setup.width = Int(Double(display.width) * scale); setup.height = Int(Double(display.height) * scale); setup.showsCursor = true
        let filter: SCContentFilter
        if let target {
            guard target.display == number, PrivateWindow.eligible(target.bundle, hidden: hidden),
                  let window = content.windows.first(where: { target.matches($0.windowID, $0.owningApplication?.processID, $0.owningApplication?.bundleIdentifier) }),
                  window.isOnScreen, window.windowLayer == 0, window.frame.intersects(CGDisplayBounds(number)) else { return nil }
            filter = SCContentFilter(display: display, including: [window])
            setup.showsCursor = false
            setup.includeChildWindows = false
        } else {
            filter = SCContentFilter(display: display, excludingApplications: mine, exceptingWindows: [])
        }
        let image: CGImage
        do { image = try await ScreenWatch.capturing { try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: setup) } }
        catch { failure = Self.said(error); return nil }
        // Off the main thread: the creature keeps moving meanwhile.
        let greyscale = await Task.detached { ScreenLook.grey(image, origin: .zero, width: image.width, height: image.height) }.value
        if let greyscale, blankFrame(greyscale.pixels) { failure = blank; return nil }
        async let encoded = Task.detached { NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.8]) }.value
        async let straight = Task.detached { greyscale.map { Array(ScreenEdges.lines(in: $0).sorted { $0.length > $1.length }.prefix(40)) } ?? [] }.value
        guard let jpeg = await encoded else { failure = "the picture could not be encoded"; return nil }

        // The shapes: the front app's named controls on this display, then the longest lines.
        let front = NSWorkspace.shared.frontmostApplication, cgDisplay = CGDisplayBounds(number)
        var shapes: [[String: Any]] = [], rects: [String: CGRect] = [:]
        func add(_ id: String, _ what: String, _ r: CGRect) {
            let f = CGRect(x: max(0, min(1, r.minX)), y: max(0, min(1, r.minY)), width: max(0, min(1, r.maxX) - max(0, r.minX)), height: max(0, min(1, r.maxY) - max(0, r.minY)))
            rects[id] = f
            let round = { (v: CGFloat) in (Double(v) * 1000).rounded() / 1000 }
            shapes.append(["id": id, "what": what, "x0": round(f.minX), "y0": round(f.minY), "x1": round(f.maxX), "y1": round(f.maxY)])
        }
        if target == nil, let front, front.processIdentifier != ProcessInfo.processInfo.processIdentifier, !PrivateApps.covers(front.bundleIdentifier, in: hidden), AXIsProcessTrusted() {
            // Their places are asked for there too: an app that hangs must not hold the main thread.
            let pid = front.processIdentifier
            let found = await Task.detached { ScreenFinder.placed(of: pid, budget: 1500, most: 80, on: cgDisplay) }.value
            for (n, (role, label, r)) in found.enumerated() {
                add("E\(n + 1)", "\(role.replacingOccurrences(of: "AX", with: "").lowercased()) \"\(label)\"",
                    CGRect(x: (r.minX - cgDisplay.minX) / cgDisplay.width, y: (r.minY - cgDisplay.minY) / cgDisplay.height, width: r.width / cgDisplay.width, height: r.height / cgDisplay.height))
            }
        }
        do {
            let w = CGFloat(image.width), h = CGFloat(image.height)
            for (k, line) in await straight.enumerated() {
                let r = line.horizontal ? CGRect(x: CGFloat(line.from) / w, y: CGFloat(line.at) / h, width: CGFloat(line.length) / w, height: 0)
                    : CGRect(x: CGFloat(line.at) / w, y: CGFloat(line.from) / h, width: 0, height: CGFloat(line.length) / h)
                add("L\(k + 1)", line.horizontal ? "horizontal line" : "vertical line", r)
            }
        }
        // The front window under the pointer's display, so the marks can follow it.
        let window = WindowList.rows().first { ($0[kCGWindowOwnerPID as String] as? pid_t) == front?.processIdentifier && ($0[kCGWindowLayer as String] as? Int) == 0 }?[kCGWindowNumber as String] as? CGWindowID
        return Look(jpeg: jpeg, preview: NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height)), display: screen.frame,
                    shapes: shapes, rects: rects, window: target != nil || PrivateApps.covers(front?.bundleIdentifier, in: hidden) ? nil : window,
                    app: target != nil || PrivateApps.covers(front?.bundleIdentifier, in: hidden) ? "a private app" : front?.localizedName ?? "the screen")
    }

    // macOS's error in a few words: its domain and code, and a refusal of Screen Recording as such.
    static func said(_ error: Error) -> String {
        let e = error as NSError
        if e.domain == SCStreamErrorDomain, e.code == SCStreamError.userDeclined.rawValue { return noAccess }
        return "\(e.domain) \(e.code)"
    }

    // A mark that names a shape is put on it exactly; one with points stays as it is.
    static func resolve(_ given: [Any], rects: [String: CGRect]) -> [Mark] {
        Array(given.compactMap { any -> Mark? in
            guard var d = any as? [String: Any] else { return nil }
            if let id = d["shape"] as? String, let r = rects[id], let kind = Mark.Kind(rawValue: (d["kind"] as? String ?? "").lowercased()) {
                let pad = kind == .circle ? 0.012 : 0.004
                switch kind {
                case .circle, .box: d["points"] = [[r.minX - pad, r.minY - pad], [r.maxX + pad, r.maxY + pad]]
                case .underline: d["points"] = [[r.minX, r.maxY + 0.004], [r.maxX, r.maxY + 0.004]]
                case .line: d["points"] = [[r.minX, r.minY], [r.maxX, r.maxY]]
                case .arrow:
                    let from = (d["points"] as? [Any])?.first ?? [max(0, r.minX - 0.1), r.midY]
                    d["points"] = [from, [max(0, r.minX - 0.005), r.midY]]
                case .cross: d["points"] = [[r.midX, r.midY]]
                case .label: d["points"] = [[min(0.95, r.maxX + 0.01), r.minY]]
                case .path: d["points"] = [[r.minX, r.minY], [r.maxX, r.minY], [r.maxX, r.maxY], [r.minX, r.maxY], [r.minX, r.minY]]
                }
            }
            return Mark.read(d)
        }.prefix(Mark.most))
    }
}

// The visible look before a picture the user asked for: the creature looks about, and Esc, wherever the
// keyboard is, calls it off until the picture has been taken. An act under way (Errands) carries on beneath it.
// A listen to the Mac's sound shows the same way, listening instead of looking about.
@MainActor final class LookWatch {
    var keys: [Any] = []
    let shown: Mood
    init(shown: Mood) { self.shown = shown }
}
extension Model {
    func beginVisibleLook(_ shown: Mood = .searching) -> LookWatch {
        lookCalledOff = false
        let watch = LookWatch(shown: shown)
        lookingAs.append(shown)
        let esc: (NSEvent) -> Void = { [weak self] e in if e.keyCode == 53 { MainActor.assumeIsolated { self?.lookCalledOff = true } } }
        if !Self.underTest {
            if let g = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: esc) { watch.keys.append(g) }
            if let l = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { esc($0); return $0 }) { watch.keys.append(l) }
        }
        return watch
    }
    func endVisibleLook(_ watch: LookWatch?) {
        guard let watch else { return }
        for k in watch.keys { NSEvent.removeMonitor(k) }
        watch.keys = []
        if let i = lookingAs.firstIndex(of: watch.shown) { lookingAs.remove(at: i) }
    }
}
