// The focused app's selection, read through macOS Accessibility. Electron apps (Obsidian, Slack, VS Code) build
// their accessibility only when asked, so the front app is asked once and read again (TOOL-001). Never simulate
// Copy or inspect the whole document. A selection event carries only metadata.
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
        let found = readField(attribute: { key in
            var value: CFTypeRef?
            guard !silent, answered(AXUIElementCopyAttributeValue(element, key, &value)) else { return nil }
            return value
        }, parameterized: { key, range in
            var value: CFTypeRef?
            guard !silent, answered(AXUIElementCopyParameterizedAttributeValue(element, key, range, &value)) else { return nil }
            return value
        })
        // Where it came from, so a result can replace it there later (TOOL-141); only the field and its text.
        target = found.map { let field = Field.live(element); return Target(field: field, text: $0, location: location(field)) }
        return found
    }

    // The field a selection was read from, and the text it had then.
    struct Target {
        let field: Field
        let text: String
        var location: Int? = nil        // where the selection began, when the app says: the same word elsewhere isn't it
    }
    static func location(_ field: Field) -> Int? {
        guard let value = field.attribute(kAXSelectedTextRangeAttribute as CFString), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var span = CFRange()
        return AXValueGetValue(value as! AXValue, .cfRange, &span) ? span.location : nil
    }

    // Why a replace was left undone, for the conversation (English) and the user (their language).
    enum Refusal: Equatable {
        case changed, readOnly, refused, unconfirmed
        var why: String {
            switch self {
            case .changed: return "The selection changed since it was read (or the field is gone), so it was left as it is."
            case .readOnly: return "That app doesn't let its text be changed from outside (it is read-only, or it doesn't allow it)."
            case .refused: return "The app refused the change."
            case .unconfirmed: return "The change was sent, but the app didn't confirm it: the user should check the text."
            }
        }
        var forUser: String {
            switch self {
            case .changed: return Language.pick("I left the text as it was: the selection changed since I read it.", "Текст лишився як був: виділення змінилося відтоді, як його прочитано.")
            case .readOnly: return Language.pick("I left the text as it was: that app doesn't let me change its text.", "Текст лишився як був: цей застосунок не дає змінювати свій текст.")
            case .refused: return Language.pick("I left the text as it was: the app refused the change.", "Текст лишився як був: застосунок відмовив у зміні.")
            case .unconfirmed: return Language.pick("I sent the change, but the app didn't confirm it. Please check the text.", "Зміну надіслано, але застосунок її не підтвердив. Перевірте текст.")
            }
        }
    }
    static var target: Target?

    // A field's Accessibility calls, at the boundary so tests can supply one.
    struct Field {
        let attribute: (CFString) -> CFTypeRef?
        let parameterized: (CFString, AXValue) -> CFTypeRef?
        let settable: (CFString) -> Bool
        let set: (CFString, CFTypeRef) -> Bool
        @MainActor static func live(_ element: AXUIElement) -> Field {
            Field(attribute: { key in
                var value: CFTypeRef?
                return AXUIElementCopyAttributeValue(element, key, &value) == .success ? value : nil
            }, parameterized: { key, range in
                var value: CFTypeRef?
                return AXUIElementCopyParameterizedAttributeValue(element, key, range, &value) == .success ? value : nil
            }, settable: { key in
                var can: DarwinBoolean = false
                return AXUIElementIsAttributeSettable(element, key, &can) == .success && can.boolValue
            }, set: { key, value in AXUIElementSetAttributeValue(element, key, value) == .success })
        }
    }

    // Put new text in place of the selection it was read from (TOOL-141). Only when the same text is still selected
    // there and the field takes a change; nil when done, else why it was left as it was. Never through the clipboard.
    static func replace(_ target: Target, with new: String) -> Refusal? {
        let field = target.field
        guard readField(attribute: field.attribute, parameterized: field.parameterized) == target.text else { return .changed }
        let before = location(field)
        if let was = target.location, before != was { return .changed }
        guard field.settable(kAXSelectedTextAttribute as CFString) else { return .readOnly }
        guard field.set(kAXSelectedTextAttribute as CFString, new as CFString) else { return .refused }
        // Where the app reports the range, the new text should be there now. An app may apply it a moment later or
        // write line ends its own way, so a mismatch is "not confirmed", never "nothing changed".
        if let start = before {
            var now = CFRange(location: start, length: new.utf16.count)
            let flat = { (t: String) in t.replacingOccurrences(of: "\r\n", with: "\n") }
            if let range = AXValueCreate(.cfRange, &now) {
                let there = field.parameterized(kAXStringForRangeParameterizedAttribute as CFString, range) as? String
                if there.map(flat) != flat(new) { note("replace: not confirmed"); return .unconfirmed }
            }
        }
        note("replace: done")
        return nil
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

    // Electron apps answer Accessibility only once asked to (AXManualAccessibility); other apps refuse the attribute.
    // True only when a front app took it just now, so a second read may find what the first could not.
    static var woken: Set<pid_t> = []
    static func wakeFront() -> Bool {
        guard allowed(), let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier, !woken.contains(front.processIdentifier) else { return false }
        let app = AXUIElementCreateApplication(front.processIdentifier)
        AXUIElementSetMessagingTimeout(app, patience)
        let done = AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue) == .success
        woken.insert(front.processIdentifier)      // asked once per app run, taken or not
        note("wake: \(done ? "taken" : "refused")")
        return done
    }
}
