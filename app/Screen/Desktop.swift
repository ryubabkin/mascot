// What it may perceive on the desktop: where it is and its own
// things there, and the lie of the desktop: the screens, and the windows in view, front to back, with whose they are.
// Never what is in them: no titles, no pictures (outlines and owners need no Screen Recording access). An app the user
// keeps private (PrivateApps) is not named. Things are named, not measured: every place is told in words, and each
// screen and window gets a name the movements take back. Rectangles count from the top left of the main screen, as
// in HideSeek.swift.
import AppKit

enum Desktop {
    struct Screen: Equatable { let name: String; let frame: CGRect; let visible: CGRect }
    struct Named: Equatable { let name: String; let win: Win }
    static let most = 15                // windows told, the front ones; the rest are counted

    // The main screen (the one with the menu bar) is "main"; the others are named by where they are beside it.
    static func screens(_ all: [(frame: CGRect, visible: CGRect)]) -> [Screen] {
        guard let main = all.first else { return [] }
        var used: [String: Int] = [:]
        return all.enumerated().map { i, s in
            var name = "main"
            if i > 0 {
                let dx = s.frame.midX - main.frame.midX, dy = s.frame.midY - main.frame.midY
                name = abs(dx) >= abs(dy) ? (dx > 0 ? "right" : "left") : (dy > 0 ? "below" : "above")
            }
            used[name, default: 0] += 1
            return Screen(name: used[name]! > 1 ? "\(name) \(used[name]!)" : name, frame: s.frame, visible: s.visible)
        }
    }
    @MainActor static func screensNow() -> [Screen] {
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return screens(NSScreen.screens.map { (WindowList.flip($0.frame, top), WindowList.flip($0.visibleFrame, top)) })
    }

    // Each window's name: its app's ("Safari"; the next one of the same app "Safari 2"), or "window" when it may not
    // be named. The names are told and taken back by the movements; which window each meant is kept by the model.
    static func named(_ windows: [Win], owner: (Win) -> String?) -> [Named] {
        var used: [String: Int] = [:]
        return windows.map { w in
            let base = owner(w) ?? "window"
            used[base, default: 0] += 1
            return Named(name: used[base]! > 1 ? "\(base) \(used[base]!)" : base, win: w)
        }
    }
    // Whose it is, if it may be said: not for an app kept private, nor for a window whose app can't be told (a helper
    // process, whose name may carry a private app's), nor for one whose name holds a private app's name. Fails closed.
    @MainActor static func owner(_ w: Win) -> String? {
        let list = PrivateApps.list
        guard !w.owner.isEmpty, let bundle = NSRunningApplication(processIdentifier: w.pid)?.bundleIdentifier, !PrivateApps.covers(bundle, in: list) else { return nil }
        return mayName(w.owner, privateNames: list.map(PrivateApps.name)) ? w.owner : nil
    }
    static func mayName(_ owner: String, privateNames: [String]) -> Bool {
        !privateNames.contains { !$0.isEmpty && owner.localizedCaseInsensitiveContains($0) }
    }

    // The screen most of it is on.
    static func screen(of r: CGRect, in screens: [Screen]) -> Screen? {
        let area = { (s: Screen) -> CGFloat in let o = s.frame.intersection(r); return o.isNull ? 0 : o.width * o.height }
        return screens.filter { area($0) > 0 }.max { area($0) < area($1) }
    }
    // Where on its screen, in words ("in the lower part, at the right").
    static func place(_ r: CGRect, on s: Screen) -> String {
        let top = s.frame.maxY      // any line flips both alike
        return ScreenFinder.whereabouts(WindowList.flip(r, top), on: WindowList.flip(s.frame, top))
    }
    static func size(_ r: CGRect, on s: Screen) -> String {
        let share = (r.width * r.height) / max(1, s.visible.width * s.visible.height)
        return share >= 0.85 ? "fills the screen" : share >= 0.45 ? "large" : share >= 0.15 ? "middle-sized" : "small"
    }
    // How much of it the windows in front cover, from points spread over it.
    static func covered(_ r: CGRect, by front: [CGRect]) -> Double {
        guard !front.isEmpty else { return 0 }
        let n = 12
        var hit = 0
        for i in 0..<n { for j in 0..<n {
            let p = CGPoint(x: r.minX + r.width * (Double(i) + 0.5) / Double(n), y: r.minY + r.height * (Double(j) + 0.5) / Double(n))
            if front.contains(where: { $0.contains(p) }) { hit += 1 }
        } }
        return Double(hit) / Double(n * n)
    }

    // The answer: the screens, where it is, the windows front to back, its own things. "me": the creature, nil while
    // it is out of sight; "away": what it is doing instead, in words (hiding, running about in a game); "own": its
    // things, each with where it is. Windows on no screen are left out: they are not in view.
    static func told(screens: [Screen], windows all: [Named], me: CGRect?, away: String?, own: [(what: String, frames: [CGRect])]) -> String {
        let windows = all.filter { screen(of: $0.win.frame, in: screens) != nil }
        func on(_ r: CGRect) -> String {
            guard let s = screen(of: r, in: screens) else { return "off the screens" }
            return "on \"\(s.name)\", \(place(r, on: s))"
        }
        var lines: [String] = []
        func beside(_ name: String) -> String {
            let w = name.split(separator: " ").first.map(String.init) ?? name
            return w == "main" ? "with the menu bar" : w == "above" || w == "below" ? "\(w) the main one" : "\(w) of the main one"
        }
        let names = screens.map { "\"\($0.name)\" (\(beside($0.name)))" }
        lines.append("Screens: " + (names.isEmpty ? "none to be seen." : names.joined(separator: ", ") + "."))
        if let away {
            lines.append("You: \(away).")
        } else if let me {
            let middle = CGPoint(x: me.midX, y: me.midY)
            let over = windows.prefix(most).first { $0.win.frame.contains(middle) }
            lines.append("You: \(on(me)), " + (over.map { "in front of \"\($0.name)\"" } ?? "over the empty desktop") + ".")
        } else {
            lines.append("You: out of sight.")
        }
        if windows.isEmpty {
            lines.append("Windows: none in view.")
        } else {
            lines.append("Windows, front to back, by whose they are (nothing in them is read):")
            for (i, w) in windows.prefix(most).enumerated() {
                let f = w.win.frame, front = windows[..<i].map(\.win.frame), hid = covered(f, by: front)
                let seen = hid < 0.15 ? "in view" : hid < 0.7 ? "partly behind others" : "mostly behind others"
                let size = screen(of: f, in: screens).map { Self.size(f, on: $0) } ?? ""
                lines.append("- \"\(w.name)\": \(on(f)); \(size); \(seen)")
            }
            if windows.count > most { lines.append("- and \(windows.count - most) more behind them") }
        }
        let things = own.compactMap { t -> String? in
            guard let first = t.frames.first else { return nil }
            return "\(t.what), \(on(t.frames.dropFirst().reduce(first) { $0.union($1) }))"
        }
        lines.append("Your own things: " + (things.isEmpty ? "none on the screen." : things.joined(separator: "; ") + "."))
        return lines.joined(separator: "\n")
    }
}
