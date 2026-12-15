// Who the assistant is to the user: its name in English and Ukrainian, from the chosen character's text
// (CharacterText; Settings → Buddy → Name edits it), and he or she, which follows the chosen voice. The instructions, the wake phrase and the commands the
// app answers itself all go by these.
import Foundation
import AVFoundation

enum Persona {
    static let defaultName = "Buddy", defaultNameUk = "Жучок"
    // A name the user gave in one language only is its name in the other too, until they give one there: Settings
    // shows only the field of the language chosen, so "Buddy" or "Жучок" must not linger in the other.
    static var name: String {
        let t = CharacterText.chosen, own = cleaned(t["name"], defaultName)
        guard !given("name"), given("nameUk") else { return own }
        let latin = latin(nameUk); return latin.isEmpty ? own : latin
    }
    static var nameUk: String {
        let t = CharacterText.chosen, own = cleaned(t["nameUk"], t["name"].isEmpty ? defaultNameUk : cleaned(t["name"], defaultName))
        return !given("nameUk") && given("name") ? cleaned(t["name"], own) : own
    }
    // Given by the user: different from what the character itself says.
    private static func given(_ key: String) -> Bool {
        let t = CharacterText.chosen, base = CharacterText.base(CharacterText.chosenId)?[key] ?? ""
        return !t[key].trimmingCharacters(in: .whitespaces).isEmpty && t[key] != base
    }
    // A Ukrainian name in Latin letters, for English speech and the English wake phrase: Мурка → Murka, Їжачок → Yizhachok.
    private static let latinLetters: [Character: String] = ["а": "a", "б": "b", "в": "v", "г": "h", "ґ": "g", "д": "d", "е": "e", "є": "ye", "ж": "zh", "з": "z", "и": "y", "і": "i", "ї": "yi", "й": "y",
            "к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u", "ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch",
            "ь": "", "ю": "yu", "я": "ya", "'": "", "’": "", "ʼ": ""]
    static func latin(_ s: String) -> String {
        let map = latinLetters
        var out = ""
        for c in s {
            let low = Character(c.lowercased())
            guard let m = map[low] else { out.append(c); continue }
            out += c == low ? m : m.prefix(1).uppercased() + m.dropFirst()
        }
        return out.trimmingCharacters(in: .whitespaces)
    }
    static var shown: String { Language.pick(name, nameUk) }
    private static func cleaned(_ s: String?, _ otherwise: String) -> String {
        let t = (s ?? "").trimmingCharacters(in: .whitespaces)
        return t.isEmpty || t.count > 24 ? otherwise : t
    }

    // How a Ukrainian calls someone by name: Жучок → Жучку, Іван → Іване, Мія → Міє, Мурка → Мурко.
    static func vocatives(_ name: String) -> [String] {
        let n = name.lowercased()
        var forms = [n]
        if n.hasSuffix("ок") { forms.append(String(n.dropLast(2)) + "ку") }
        if n.hasSuffix("а") { forms += [String(n.dropLast()) + "о", String(n.dropLast()) + "у"] }
        if n.hasSuffix("я") { forms += [String(n.dropLast()) + "є", String(n.dropLast()) + "ю"] }
        if n.hasSuffix("й") || n.hasSuffix("ь") { forms.append(String(n.dropLast()) + "ю") }
        if let last = n.last, "бвгґджзклмнпрстфхцчшщ".contains(last) { forms += [n + "е", n + "у"] }
        return forms
    }
    // Every spelling its names may come in, for regular expressions: the names, the Ukrainian ones'
    // vocatives, and the old name, which still precedes commands harmlessly.
    static var spellings: [String] {
        var all = [name.lowercased()] + vocatives(nameUk) + ["claude", "клод", "клоде"]
        if name.lowercased() == "buddy" { all += ["buddie", "budy"] }
        return Array(Set(all)).sorted { $0.count > $1.count }
    }
    static var alternation: String { spellings.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|") }

    // He or she, from the character's voice for the reply language.
    @MainActor static var gender: String {
        if Language.isUkrainian {
            let v = Speaker.characterVoiceUk
            if v.isEmpty { return "female" }                                  // Supertonic F2
            if v.hasPrefix("supertonic:") { return v.dropFirst(11).hasPrefix("M") ? "male" : "female" }
            if v.hasPrefix("holos:") { return Speaker.holosMale.contains(String(v.dropFirst(6))) ? "male" : "female" }
            return Speaker.ukrainianVoice?.gender == .male ? "male" : "female"
        }
        let v = Speaker.characterVoice
        if v.isEmpty { return "female" }                                      // Kokoro af_heart
        if v.hasPrefix("kokoro:") { let k = v.dropFirst(7); return k.hasPrefix("am_") || k.hasPrefix("bm_") ? "male" : "female" }
        return AVSpeechSynthesisVoice(identifier: v)?.gender == .male ? "male" : "female"
    }
}
