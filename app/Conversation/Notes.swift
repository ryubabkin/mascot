// Its own notes about the user: notes.md in the app's folder, one sentence a line, written by the helper
// at each compaction from the summary's NOTES: block (bridge/bridge.mjs, takeNotes). Shown in Settings, where any line
// can be deleted; the helper reads the file again before the next request.
import Foundation

// Words written by a model, kept as plain words on one line: nothing that could pass for markup, a link or an
// instruction block. Used for the rules the user gives for its scenes.
enum Plain {
    static let longest = 160
    static func clean(_ text: String) -> String? {
        let allowed = CharacterSet.letters.union(.decimalDigits).union(CharacterSet(charactersIn: " ,.;:'’\"()-!?%/+"))
        let plain = String(String.UnicodeScalarView(text.unicodeScalars.map { allowed.contains($0) ? $0 : " " }))
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        let cut = String(plain.prefix(longest)).trimmingCharacters(in: .whitespaces)
        return cut.count >= 4 && cut.contains(where: \.isLetter) ? cut : nil
    }
}

enum Notes {
    static var file: URL { Setup.userFolder.appending(path: "notes.md") }
    // What its looks around learned about how the user takes it: its own sentences, written by the helper.
    static var looks: URL { Setup.userFolder.appending(path: "looks.md") }
    static func lines(in file: URL) -> [String] {
        ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    static var all: [String] { lines(in: file) }
    @discardableResult static func delete(_ line: String, in file: URL = file) -> Bool {
        let now = lines(in: file)
        guard now.contains(line) else { return false }
        do {
            try Data((now.filter { $0 != line }.joined(separator: "\n") + "\n").utf8).write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            return true
        } catch { return false }
    }
}
