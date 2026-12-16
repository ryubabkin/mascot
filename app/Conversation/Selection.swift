// The focused app's selection, read through macOS Accessibility. Never simulate Copy or
// inspect the whole document. A selection event carries only metadata.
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

    // Why no selection can be read at all right now, in words for the user; nil when nothing stands in the way.
    // Secure input is system-wide: while any app holds it (Terminal's Secure Keyboard Entry, a password
    // manager), macOS hides every app's selection.
    static func blocked() -> String? {
        IsSecureEventInputEnabled() ? "macOS hides selected text while another app has secure keyboard entry on (for example Terminal's Secure Keyboard Entry or a password manager). Ask the user to turn it off, or to paste the passage." : nil
    }

    // How long one Accessibility call may wait for the front app. Without it a hung app holds each call for
    // the system's default (seconds), on the main thread, before the microphone opens.
    static let patience: Float = 0.5

    // What the focused field reports as selected. Nothing is touched. Password fields are left alone.
    // Once the app fails to answer in time, no further call is made to it.
    static func reported() -> String? {
        guard allowed() else { note("reported: no Accessibility access"); return nil }
        guard blocked() == nil else { note("reported: secure input is on"); return nil }
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, patience)
        var focused: CFTypeRef?
        let asked = AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused)
        guard asked == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { note("reported: no focused element (error \(asked.rawValue))"); return nil }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, patience)
        var silent = false
        func answered(_ error: AXError) -> Bool {
            if error == .cannotComplete { silent = true; note("reported: the app did not answer in time") }
            return error == .success
        }
        return readField(attribute: { key in
            var value: CFTypeRef?
            guard !silent, answered(AXUIElementCopyAttributeValue(element, key, &value)) else { return nil }
            return value
        }, parameterized: { key, range in
            var value: CFTypeRef?
            guard !silent, answered(AXUIElementCopyParameterizedAttributeValue(element, key, range, &value)) else { return nil }
            return value
        })
    }

    // Keep macOS calls at the boundary so tests can supply a focused field without
    // bypassing the password check, attribute names or UTF-16 range validation.
    static func readField(attribute: (CFString) -> CFTypeRef?,
                          parameterized: (CFString, AXValue) -> CFTypeRef?) -> String? {
        if attribute(kAXSubroleAttribute as CFString) as? String == kAXSecureTextFieldSubrole as String {
            note("reported: password field"); return nil
        }
        if let text = attribute(kAXSelectedTextAttribute as CFString) as? String,
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            note("reported: got text")
            return text
        }
        guard let value = attribute(kAXSelectedTextRangeAttribute as CFString),
              CFGetTypeID(value) == AXValueGetTypeID() else {
            note("reported: no selected range"); return nil
        }
        let range = value as! AXValue
        var span = CFRange()
        guard AXValueGetType(range) == .cfRange, AXValueGetValue(range, .cfRange, &span),
              span.location >= 0, span.length > 0, span.length <= Clip.limit * 4 else { return nil }
        guard let text = parameterized(kAXStringForRangeParameterizedAttribute as CFString, range) as? String,
              text.utf16.count == span.length,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            note("reported: no text for selected range"); return nil
        }
        note("reported: got text by range")
        return text
    }
}
