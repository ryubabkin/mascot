// The conversation language: English or Ukrainian. One recogniser listens to one language, so the
// user chooses it in Settings.
import Foundation

enum Language {
    static var isUkrainian: Bool { UserDefaults.standard.string(forKey: "language") == "uk" }
    static var code: String { isUkrainian ? "uk" : "en" }
    static var speechLocale: Locale { Locale(identifier: isUkrainian ? "uk-UA" : "en-US") }
    // The few things the app itself says or shows.
    static func pick(_ english: String, _ ukrainian: String) -> String { isUkrainian ? ukrainian : english }
    static func isCyrillic(_ text: String) -> Bool { text.range(of: "\\p{Cyrillic}", options: .regularExpression) != nil }
}
