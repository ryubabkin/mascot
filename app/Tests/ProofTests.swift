import AppKit
extension SelfTests {
    static func proof(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-proof" else { return }
        let source = "Ada speling, помилкки.\n`speling`\nlet code = speling"
        let review = Proofreading.review(source)
        precondition(review.applying([]) == source)
        precondition(review.edits.allSatisfy { ["speling","помилкки"].contains($0.original) })
        let text = review.applying(Set(review.edits.indices))
        precondition(text.hasSuffix("\n`speling`\nlet code = speling") && text.hasPrefix("Ada "))
        if NSSpellChecker.shared.availableLanguages.contains("en") { precondition(text.contains("spelling,")) }
        if NSSpellChecker.shared.availableLanguages.contains("uk") { precondition(text.contains("помилки.")) }
        print("PASS local spelling and selective diff", review.edits.count)
        exit(0)
    }
}
