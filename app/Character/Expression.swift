// A quick expression the assistant chooses for a reply or a line of its own: eyes, a mouth and a small
// sign above the head, in up to three words ("happy smile !"). No second model call: it comes in the
// reply's stage line (bridge/stage-filter.mjs), a look's, or the quick judge's first face, and shows at once.
import Foundation

struct Expression: Equatable {
    // The words every character's script takes for its eyes and mouth (assistant/scripts/CHARACTER.md).
    enum Eyes: String, CaseIterable { case open, closed, happy, wide, left, right, up, down, wink, sad, squint, cross }
    enum Mouth: String, CaseIterable { case none, smile, open, frown, grin, o }
    enum Sign: String, CaseIterable { case question = "?", exclaim = "!", heart, drop, bulb, zzz, note, spark }
    var eyes: Eyes?, mouth: Mouth?, sign: Sign?

    // Unknown words are left out; nil when nothing is left.
    init?(_ words: String) {
        for w in words.lowercased().split(separator: " ").map(String.init).prefix(3) {
            if eyes == nil, let e = Eyes(rawValue: w) { eyes = e }
            else if mouth == nil, let m = Mouth(rawValue: w) { mouth = m }
            else if sign == nil, let s = Sign(rawValue: w) { sign = s }
        }
        if eyes == nil && mouth == nil && sign == nil { return nil }
    }

    // How long it shows: until a little after the line starts being said, or a while if it isn't said.
    static let unsaid = 4.0, afterSaying = 2.5

    // The moods it may show in: the ordinary ones. Listening, asking, an error, being shaken and the
    // rest are reflexes and always win.
    static func shows(in mood: Mood) -> Bool { [.talking, .idle, .thinking].contains(mood) }
}
