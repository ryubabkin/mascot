import AppKit

@MainActor enum Proofreading {
    struct Edit {
        let span: NSRange
        let original: String
        let suggestion: String
    }
    struct Review {
        let source: String
        var edits = [Edit]()
        var hints = [String]()
        func applying(_ selected: Set<Int>) -> String {
            let result = NSMutableString(string: source)
            for (i, edit) in edits.enumerated().reversed() where selected.contains(i) {
                result.replaceCharacters(in: edit.span, with: edit.suggestion)
            }
            return String(result)
        }
    }

    static func review(_ source: String) -> Review {
        let checker = NSSpellChecker.shared, tag = NSSpellChecker.uniqueSpellDocumentTag()
        defer { checker.closeSpellDocument(withTag: tag) }
        var result = Review(source: source)
        let raw = source as NSString
        let words = try! NSRegularExpression(pattern: #"`[^`]*`|\S+"#)
        let valid = try! NSRegularExpression(pattern: #"^[a-zа-яіїєґ’']{3,48}$"#)
        var code = false, checks = 0
        raw.enumerateSubstrings(in: NSRange(location: 0, length: raw.length), options: .byLines) { line, range, _, stop in
            guard let line else { return }
            if line.contains("```") { code.toggle(); return }
            guard !code, !line.contains("{"), !line.contains("="), !line.hasPrefix("    ") else { return }
            let uk = line.range(of: "[А-Яа-яІіЇїЄєҐґ]", options: .regularExpression) != nil
            if !line.contains("`"), !line.contains("://"), result.hints.count < 4, range.length <= 800 {
                var details: NSArray?
                _ = checker.checkGrammar(of: line, startingAt: 0, language: uk ? "uk" : "en", wrap: false,
                                         inSpellDocumentWithTag: tag, details: &details)
                if let detail = details?.firstObject as? [String:Any], let hint = detail["NSGrammarUserDescription"] as? String {
                    result.hints.append(hint)
                }
            }
            for match in words.matches(in: source, range: range) {
                checks += 1
                if checks > 350 || result.edits.count >= 16 { result.hints.append("Review limit reached. Select a smaller passage to continue."); stop.pointee = true; break }
                let token = raw.substring(with: match.range)
                let word = token.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:()“”\""))
                let span = raw.range(of: word, options: [], range: match.range)
                guard !token.contains("`"), valid.firstMatch(in: word, range: NSRange(location: 0, length: word.utf16.count)) != nil else { continue }
                let language = word.first?.isASCII == true ? "en" : "uk"
                let found = checker.checkSpelling(of: word, startingAt: 0, language: language, wrap: false, inSpellDocumentWithTag: tag, wordCount: nil)
                guard found.location == 0, found.length == word.utf16.count,
                      let guess = checker.guesses(forWordRange: found, in: word, language: language, inSpellDocumentWithTag: tag)?.first,
                      !guess.isEmpty, guess != word else { continue }
                result.edits.append(Edit(span: span, original: word, suggestion: guess))
            }
        }
        return result
    }
}
