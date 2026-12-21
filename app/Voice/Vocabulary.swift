import Foundation

struct Vocabulary: Codable {
    struct Term: Identifiable, Codable, Equatable {
        var id = UUID()
        var word: String, language: String, scope: String
        var spoken = "", pinned = false, enabled = true, confirmed = true
        var evidence = 0, lastTurn: UUID?, lastUse = Date(), corrections: [Date] = []
        var key: String { Vocabulary.key(word) }
    }
    var terms: [Term] = []
    var learn = false
    static func key(_ word: String) -> String {
        word.precomposedStringWithCanonicalMapping.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    mutating func prune(_ now: Date) {
        let keep = terms.filter { !$0.confirmed && now.timeIntervalSince($0.lastUse) < 30 * 86400 }
            .sorted { $0.lastUse > $1.lastUse }.prefix(200)
        terms = terms.filter(\.confirmed) + keep
    }

    // Only directly typed identifiers are evidence. No dictation, model replies, files or clipboard scans.
    mutating func observe(_ line: String, language: String, scope: String, turn: UUID, now: Date) {
        guard learn, !scope.isEmpty, line.count <= 300 else { return }
        prune(now)
        for token in line.split(whereSeparator: \.isWhitespace) {
            let word = String(token).trimmingCharacters(in: CharacterSet(charactersIn: ".,!?()"))
            guard (5...24).contains(word.count), word.allSatisfy(\.isLetter),
                  word.range(of: #"\p{Ll}\p{Lu}"#, options: .regularExpression) != nil else { continue }
            if let i = terms.firstIndex(where: { $0.key == Self.key(word) && $0.scope == scope && $0.language == language }) {
                guard terms[i].lastTurn != turn, terms[i].enabled else { continue }
                terms[i].lastTurn = turn
                terms[i].evidence = min(10, terms[i].evidence + 1)
                terms[i].lastUse = now
            } else {
                terms.append(Term(word: word, language: language, scope: scope, confirmed: false,
                                  evidence: 1, lastTurn: turn, lastUse: now))
            }
        }
        prune(now)
    }

    mutating func demote(_ id: UUID, now: Date) {
        guard let i = terms.firstIndex(where: { $0.id == id }) else { return }
        terms[i].pinned = false
        terms[i].evidence = 0
        terms[i].enabled = false
        terms[i].corrections = Array((terms[i].corrections + [now]).suffix(8))
    }

    mutating func save(_ edit: Term, now: Date) {
        var term = edit
        term.word = term.word.trimmingCharacters(in: .whitespacesAndNewlines)
        term.spoken = term.spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.key.isEmpty, term.word.count <= 64, term.spoken.count <= 100 else { return }
        if let existing = terms.first(where: { $0.id == term.id || ($0.key == term.key && $0.language == term.language && $0.scope == term.scope) }) {
            term.pinned = existing.pinned
            term.id = existing.id
            term.corrections = Array((existing.corrections + [now]).suffix(8))
        }
        term.confirmed = true
        term.lastUse = now
        terms.removeAll { $0.id == term.id || ($0.key == term.key && $0.language == term.language && $0.scope == term.scope) }
        terms.append(term)
    }

    func active(_ language: String, scope: String, now: Date) -> [Term] {
        func rank(_ t: Term) -> Int {
            (t.confirmed ? 1000 : 0) + (t.scope.isEmpty ? 0 : 100) + (t.pinned ? 50 : 0) + min(10,t.evidence)
        }
        let ranked = terms.filter {
            $0.enabled && ($0.scope.isEmpty || $0.scope == scope) && $0.language == language &&
            ($0.confirmed || (learn && $0.evidence >= 2 && now.timeIntervalSince($0.lastUse) < 30 * 86400))
        }.sorted { rank($0) == rank($1) ? $0.lastUse > $1.lastUse : rank($0) > rank($1) }
        var seen = Set<String>()
        return ranked.filter { seen.insert($0.key).inserted }
    }

    // whisper.cpp exposes no tokenizer on our inference path. Byte-level BPE cannot
    // require more text tokens than UTF-8 bytes. Include separators and punctuation.
    static func hints(_ words: [String]) -> String {
        var chosen = [String](), seen = Set<String>()
        for word in words {
            let key = key(word)
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            let prompt = (chosen + [word]).joined(separator: ", ") + "."
            if prompt.utf8.count <= 64 { chosen.append(word) }
            if chosen.count == 12 { break }
        }
        return chosen.isEmpty ? "" : chosen.joined(separator: ", ") + "."
    }

    func prompt(_ language: String, scope: String, defaults: [String], now: Date) -> String {
        let entries = active(language, scope: scope, now: now).filter {
            !$0.scope.isEmpty || $0.pinned || ($0.word.count >= 4 && $0.word.lowercased() != $0.word && $0.word.uppercased() != $0.word)
        }
        return Self.hints(entries.map(\.word) + defaults)
    }

    func spoken(_ text: String, language: String, scope: String, now: Date) -> String {
        let entries = active(language, scope: scope, now: now).filter { !$0.spoken.isEmpty && text.localizedCaseInsensitiveContains($0.word) }
        guard !entries.isEmpty else { return text }
        let pattern = entries.map { NSRegularExpression.escapedPattern(for: $0.word) }.sorted { $0.count > $1.count }.joined(separator: "|")
        guard let re = try? NSRegularExpression(pattern: #"(?<![\p{L}\p{N}_])(?:"# + pattern + #")(?![\p{L}\p{N}_])"#, options: .caseInsensitive) else { return text }
        let result = NSMutableString(string: text)
        for match in re.matches(in: text, range: NSRange(text.startIndex...,in:text)).reversed() {
            let key = Self.key(result.substring(with: match.range))
            if let term = entries.first(where: { $0.key == key }) { result.replaceCharacters(in:match.range, with:term.spoken) }
        }
        return result as String
    }
}

@MainActor final class WordBook: ObservableObject {
    @Published private(set) var data = Vocabulary()
    @Published var scope = "" // deliberate session choice, never inferred from foreground apps
    private var file: URL?
    func open(_ url: URL) {
        file = url
        data = Store.load(Vocabulary.self, from:url) ?? Vocabulary()
        let count = data.terms.count
        data.prune(Date())
        if data.terms.count != count { Store.save(data,to:url) }
    }
    func edit(_ change: (inout Vocabulary) -> Void) {
        var next = data
        change(&next)
        data = next
        if let file { Store.save(next,to:file) }
    }
}
