// The text selected in whatever app is in front. This needs macOS's Accessibility permission, which
// would let an app read and control other apps, so it is off until the user switches it on. It is used
// only when the user calls the assistant or asks about "this", never in the background.
import AppKit
import ApplicationServices
import Carbon.HIToolbox

@MainActor enum Selection {
    static func allowed(askingMacOS: Bool = false) -> Bool {
        // The option's name is spelled out: the system's constant isn't safe to use under Swift concurrency.
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": askingMacOS] as CFDictionary)
    }

    // Which way worked, for finding faults. It never records the text, only that there was some.
    static func note(_ line: String) {
        guard UserDefaults.standard.bool(forKey: "debug") else { return }       // a usage trail: only in debug mode
        let url = Setup.log("selection.log")
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
        let entry = Data("\(ISO8601DateFormatter().string(from: Date())) front=\(front) \(line)\n".utf8)
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        if size < 100_000, let handle = try? FileHandle(forWritingTo: url) { _ = try? handle.seekToEnd(); try? handle.write(contentsOf: entry); try? handle.close() }
        else { FileManager.default.createFile(atPath: url.path, contents: entry, attributes: [.posixPermissions: 0o600]) }
    }

    // What the focused field reports as selected. Nothing is touched. Password fields are left alone.
    static func reported() -> String? {
        guard allowed() else { note("reported: no Accessibility access"); return nil }
        guard !IsSecureEventInputEnabled() else { note("reported: secure input is on"); return nil }
        var focused: CFTypeRef?
        let asked = AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute as CFString, &focused)
        guard asked == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { note("reported: no focused element (error \(asked.rawValue))"); return nil }
        let element = focused as! AXUIElement
        var subrole: CFTypeRef?, selected: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        if subrole as? String == kAXSecureTextFieldSubrole as String { note("reported: password field"); return nil }
        let got = AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selected)
        guard got == .success, let text = selected as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { note("reported: nothing (error \(got.rawValue))"); return nil }
        note("reported: got text")
        return text
    }
}
