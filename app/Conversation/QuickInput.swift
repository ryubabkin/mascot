// Two quick ways in: a line to type in (a double tap of Fn), for when speaking isn't possible,
// and "note: ..." which goes straight to today's note without Claude.
import AppKit
import SwiftUI

// MARK: - Voice notes

// A note straight to today's daily note, without Claude: one exact opening in each language, "Note"
// or «Нотатка» with a stop after it ("Note: …", "Note, …"), perhaps after its name, then the words; a number next is a sticker («нотатка 4»). Anything else, "take a note" too, goes to the conversation.
enum VoiceNote {
    static func parse(_ text: String) -> String? {
        let said = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = "^(?:(?:\(Persona.alternation))[,\\s]+)?(?:note|нотатка)(?:[:,.!—–]+|-+(?=\\s))\\s*(?![\\s\\d])(.+)$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let found = regex.firstMatch(in: said, range: NSRange(said.startIndex..., in: said)),
              let range = Range(found.range(at: 1), in: said) else { return nil }
        let words = String(said[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? nil : capitalised(words)
    }

    static func capitalised(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    // The note's heading: its first few words.
    static func title(_ text: String) -> String {
        let words = text.split(whereSeparator: \.isWhitespace).prefix(5).joined(separator: " ")
        let trimmed = words.trimmingCharacters(in: CharacterSet(charactersIn: " .,:;!?—–-"))
        return trimmed.isEmpty ? "Note" : String(trimmed.prefix(60))
    }

}

// MARK: - The line to type in

// An AppKit field: it can take the keyboard as soon as it appears, in a window whose app stays in
// the background, and it gets Esc.
struct KeyField: NSViewRepresentable {
    @ObservedObject var model: Model
    var placeholder: String
    var submit: () -> Void

    final class Field: NSTextField {
        var wantsKeyboard = false
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); grab() }
        // After the layout pass: focus can't move in the middle of one.
        func grab() {
            guard wantsKeyboard else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, wantsKeyboard, let window, currentEditor() == nil else { return }
                window.makeKey(); window.makeFirstResponder(self)
                currentEditor()?.selectedRange = NSRange(location: stringValue.utf16.count, length: 0)
            }
        }
    }

    @MainActor final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: KeyField
        init(_ parent: KeyField) { self.parent = parent }
        func controlTextDidChange(_ note: Notification) {
            if let field = note.object as? NSTextField { parent.model.typed = field.stringValue }
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            if command == #selector(NSResponder.insertNewline(_:)) { parent.submit(); return true }
            if command == #selector(NSResponder.cancelOperation(_:)) { parent.model.cancelTyping(); return true }
            return false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.delegate = context.coordinator
        field.bezelStyle = .roundedBezel
        field.font = .systemFont(ofSize: 12)
        field.lineBreakMode = .byTruncatingHead
        field.cell?.isScrollable = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != model.typed { field.stringValue = model.typed }
        field.placeholderString = placeholder
        field.wantsKeyboard = model.typing
        field.grab()
    }
}
