// Finding a thing on the screen by its name, with no picture: macOS's accessibility description of the
// app in front (its window, toolbar and menu bar) and of the Dock. Only controls and their names and
// places are read (buttons, menus, tabs, Dock icons, labels), never what is typed in a text field or a
// document's text. Needs the Accessibility permission the app already asks for selected text.
import AppKit
import ApplicationServices

struct FoundElement: Equatable, Sendable {
    var name: String, role: String, app: String
    var frame: CGRect               // in AppKit's screen coordinates (origin bottom left of the main screen)
    var place: String               // "in the Dock", "in the menu bar", "in Safari's window"
}

enum ScreenFinder {
    // The words as given: the conversation gives the control's own name (find_on_screen says so), "Menu" included.
    static func words(_ query: String) -> [String] {
        query.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    // How well a label fits the words: 3 the very name, 2 starts with it, 1 has every word, 0 not at all.
    static func score(_ label: String, _ wanted: [String]) -> Int {
        let l = label.lowercased(), joined = wanted.joined(separator: " ")
        guard !wanted.isEmpty, !l.isEmpty else { return 0 }
        if l == joined { return 3 }
        if l.hasPrefix(joined) { return 2 }
        let own = Set(l.split { !$0.isLetter && !$0.isNumber }.map(String.init))
        return wanted.allSatisfy { w in own.contains { $0 == w || $0.hasPrefix(w) && w.count >= 4 } } ? 1 : 0
    }

    // Roles whose value is the user's own text: never read.
    static let privateRoles: Set<String> = ["AXTextField", "AXTextArea", "AXSecureTextField", "AXComboBox", "AXSearchField", "AXWebArea"]

    // Everything named and on screen, best first. Off the main thread: each question to another app may wait.
    static func find(_ query: String, most: Int = 6) async -> [FoundElement] {
        let wanted = words(query)
        guard !wanted.isEmpty, AXIsProcessTrusted() else { return [] }
        let front = await MainActor.run { NSWorkspace.shared.frontmostApplication }
        if PrivateApps.covers(front?.bundleIdentifier) { return [] }      // never pictured, never read
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        let mine = ProcessInfo.processInfo.processIdentifier
        let screens = await MainActor.run { NSScreen.screens.map(\.frame) }
        let mainHeight = screens.first?.height ?? 0
        return await Task.detached {
            var found: [(FoundElement, Int)] = []
            for (app, isDock) in [(front, false), (dock, true)] {
                guard let app, app.processIdentifier != mine else { continue }
                let name = app.localizedName ?? "the app"
                for (element, role, label) in elements(of: app.processIdentifier, budget: isDock ? 400 : 3000) {
                    let s = score(label, wanted)
                    guard s > 0, var f = frame(of: element), f.width >= 4, f.height >= 4 else { continue }
                    f.origin.y = mainHeight - f.origin.y - f.height                       // accessibility counts from the top
                    guard screens.contains(where: { $0.intersects(f) }) else { continue }
                    let place = isDock ? "in the Dock" : role.hasPrefix("AXMenuBar") ? "in the menu bar" : "in \(name)'s window"
                    found.append((FoundElement(name: label, role: role.replacingOccurrences(of: "AX", with: ""), app: isDock ? "Dock" : name, frame: f, place: place), s))
                }
            }
            var seen = Set<String>()
            return found.sorted { $0.1 > $1.1 }.map(\.0).filter { seen.insert("\($0.name)|\(Int($0.frame.midX))|\(Int($0.frame.midY))").inserted }.prefix(most).map { $0 }
        }.value
    }

    // Walks an app's accessibility tree, breadth first, within a budget of elements and a short wait each.
    nonisolated static func elements(of pid: pid_t, budget: Int) -> [(AXUIElement, String, String)] {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.4)
        var queue = [root], out: [(AXUIElement, String, String)] = [], visited = 0
        let started = Date()
        while !queue.isEmpty, visited < budget, Date().timeIntervalSince(started) < 2 {
            let e = queue.removeFirst(); visited += 1
            AXUIElementSetMessagingTimeout(e, 0.4)      // each element has a limit of its own; the root's doesn't cover it
            let role = string(e, kAXRoleAttribute) ?? ""
            var labels = [string(e, kAXTitleAttribute), string(e, kAXDescriptionAttribute), string(e, kAXHelpAttribute)]
            if !privateRoles.contains(role) { labels.append(string(e, kAXValueAttribute)) }
            if let label = labels.compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) }).first(where: { !$0.isEmpty && $0.count <= 80 }) { out.append((e, role, label)) }
            // A closed menu's items are not on the screen: its children are left alone.
            if role == "AXMenu" { continue }
            var children: CFTypeRef?
            if AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &children) == .success, let list = children as? [AXUIElement] { queue += list }
        }
        return out
    }
    // The named elements on one display with their frames (accessibility coordinates), the first `most`, within two
    // seconds more: an app that stops answering gives fewer, never a wait.
    nonisolated static func placed(of pid: pid_t, budget: Int, most: Int, on display: CGRect) -> [(role: String, label: String, frame: CGRect)] {
        var out: [(role: String, label: String, frame: CGRect)] = []
        let named = elements(of: pid, budget: budget), started = Date()
        for (element, role, label) in named {
            guard out.count < most, Date().timeIntervalSince(started) < 2 else { break }
            guard let r = frame(of: element), r.width >= 4, r.height >= 4, display.intersects(r) else { continue }
            out.append((role, label, r))
        }
        return out
    }
    nonisolated static func string(_ e: AXUIElement, _ attribute: String) -> String? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, attribute as CFString, &v) == .success else { return nil }
        return v as? String
    }
    nonisolated static func frame(of e: AXUIElement) -> CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXPositionAttribute as CFString, &p) == .success, AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &s) == .success,
              let p, let s, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &point), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    // Where a frame is, in plain words, for the answer: "at the bottom of the screen, a little left of the middle".
    static func whereabouts(_ f: CGRect, on screen: CGRect) -> String {
        let x = (f.midX - screen.minX) / screen.width, y = 1 - (f.midY - screen.minY) / screen.height
        let across = x < 0.2 ? "at the left" : x > 0.8 ? "at the right" : x < 0.42 ? "left of the middle" : x > 0.58 ? "right of the middle" : "in the middle"
        let up = y < 0.12 ? "at the top" : y > 0.88 ? "at the bottom" : y < 0.4 ? "in the upper part" : y > 0.6 ? "in the lower part" : "halfway down"
        return "\(up), \(across)"
    }
}
