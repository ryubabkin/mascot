// The Settings window, with an Edit menu for its text fields.
import SwiftUI
import AppKit

@MainActor final class SettingsWindow {
    private(set) var window: NSWindow?
    static let size = NSSize(width: 760, height: 620), smallest = NSSize(width: 700, height: 420)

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
    // For any window of the app with text to type in (ToolWindows.swift too).
    static func ensureMenu() { if NSApp.mainMenu == nil { NSApp.mainMenu = editMenu() } }

    func show(_ model: Model) {
        Self.ensureMenu()
        if window == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            let host = NSHostingController(rootView: SettingsView(model: model))
            host.sizingOptions = []      // the window keeps its size, whatever page is open
            w.contentViewController = host
            w.isReleasedWhenClosed = false
            w.contentMinSize = Self.smallest
            w.setContentSize(NSSize(width: Self.size.width, height: min(Self.size.height, (NSScreen.main?.visibleFrame.height ?? 800) - 60)))
            w.center()
            window = w
        }
        window?.title = Language.pick("Settings", "Налаштування")
        NSApp.activate(ignoringOtherApps: true)    // the app has no Dock icon, so bring it forward
        window?.makeKeyAndOrderFront(nil)
    }
}
