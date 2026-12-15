// The Settings window: sized to the open tab, with an Edit menu for its text fields.
import SwiftUI
import AppKit

extension Notification.Name { static let settingsTabShown = Notification.Name("settingsTabShown") }

@MainActor final class SettingsWindow {
    private(set) var window: NSWindow?
    private var watching: NSObjectProtocol?, tabs: NSObjectProtocol?
    static let width: CGFloat = 560      // wide enough for every tab in the bar, in both languages (none in the overflow menu)
    static var tallest: CGFloat { (NSScreen.main?.visibleFrame.height ?? 800) - 60 }

    // The window as tall as the open tab's content (folded sections take no room), never taller than the screen.
    func fit() {
        guard let w = window, let root = w.contentView else { return }
        func scrolls(in v: NSView) -> [NSScrollView] { (v as? NSScrollView).map { [$0] } ?? v.subviews.flatMap(scrolls) }
        guard let shown = scrolls(in: root).first(where: { !$0.isHiddenOrHasHiddenAncestor && $0.frame.height > 0 }), let doc = shown.documentView else { return }
        let around = root.bounds.height - shown.frame.height          // the tabs above the form
        let want = min(max(doc.frame.height + around, 200), Self.tallest).rounded()
        guard abs(w.contentLayoutRect.height - want) > 1 else { return }
        var frame = w.frameRect(forContentRect: NSRect(x: 0, y: 0, width: w.contentLayoutRect.width, height: want))
        frame.origin = NSPoint(x: w.frame.minX, y: w.frame.maxY - frame.height)       // the top stays where it is
        w.setFrame(frame, display: true, animate: false)
    }

    // The app has no menu bar of its own, but the usual shortcuts in a text field need these items.
    private static func editMenu() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let menu = NSMenu(title: title)
            for (name, action, key) in items { menu.addItem(withTitle: name, action: action, keyEquivalent: key) }
            let holder = NSMenuItem(); holder.submenu = menu; main.addItem(holder)
        }
        add("File", [("Close", #selector(NSWindow.performClose(_:)), "w")])
        add("Edit", [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"),
                     ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSResponder.selectAll(_:)), "a")])
        return main
    }

    func show(_ model: Model) {
        if NSApp.mainMenu == nil { NSApp.mainMenu = Self.editMenu() }
        if window == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = Language.pick("Settings", "Налаштування")
            w.contentViewController = NSHostingController(rootView: SettingsView(model: model))
            w.isReleasedWhenClosed = false
            w.setContentSize(NSSize(width: Self.width, height: Self.tallest))
            w.center()
            window = w
            tabs = NotificationCenter.default.addObserver(forName: .settingsTabShown, object: nil, queue: .main) { [weak self] _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.fit() } }
            }
            // Whenever a form's content changes height (a section folded, a tab switched), the window follows.
            watching = NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated {
                    guard let view = note.object as? NSView, view.window === self?.window, view.enclosingScrollView?.documentView === view else { return }
                    self?.fit()
                }
            }
        }
        DispatchQueue.main.async { [weak self] in self?.fit() }
        NSApp.activate(ignoringOtherApps: true)    // the app has no Dock icon, so bring it forward
        window?.makeKeyAndOrderFront(nil)
    }
}
