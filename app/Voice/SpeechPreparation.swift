import Foundation

// Work on the synthesis copy. Keep original text for timing, receipts and tools.
enum SpeechPreparation {
    private static let literal = try! NSRegularExpression(pattern: #"\x60[^\x60]*\x60|(?:https?://|www\.|(?<!\w)/|~/)\S+|[\w.+-]+@[\w.-]+|[\w.-]+\.[a-zA-Z]{1,12}\b"#)
    private static let version = try! NSRegularExpression(pattern: #"(?<![\w.])(?:(?i:v|version\s+|версі[яїю]\s+)|[A-Z][a-zA-Z]{2,}\s+|(?=\d+\.\d+\.\d+))(\d{1,4}(?:\.\d{1,4}){1,5})(?!\w|\.\d|\s?(?:°|%|kg\b|km\b|кг\b|км\b))"#)
    private static let unit = try! NSRegularExpression(pattern: #"(\d+(?:\.\d+)?)\s?(kg|km/h|km|°C|%)(?!\w)"#)

    static func prepare(_ text: String, uk: Bool, pronounce: (String,Bool) -> String) -> String {
        func ordinary(_ s: String) -> String {
            let result = NSMutableString(string:s)
            for match in version.matches(in:s,range:NSRange(s.startIndex...,in:s)).reversed() {
                guard let r = Range(match.range(at:1),in:s) else { continue }
                let formatter = NumberFormatter()
                formatter.locale = Locale(identifier:uk ? "uk_UA":"en_US")
                formatter.numberStyle = .spellOut
                let words = s[r].split(separator:".").map { part -> String in
                    let digits = part.first == "0" ? part.map(String.init) : [String(part)]
                    return digits.map { formatter.string(for:Int($0)) ?? $0 }.joined(separator:" ")
                }
                let versionText = words.joined(separator:uk ? " крапка ":" dot ")
                if match.range(at:1).location == match.range.location + 1 {
                    result.replaceCharacters(in:match.range,with:(uk ? "версія ":"version ")+versionText)
                } else {
                    result.replaceCharacters(in:match.range(at:1),with:versionText)
                }
            }
            if !uk {
                let input = result as String
                for match in unit.matches(in:input,range:NSRange(input.startIndex...,in:input)).reversed() {
                    guard let n = Range(match.range(at:1),in:input), let u = Range(match.range(at:2),in:input) else { continue }
                    let plural = Double(input[n]) == 1 ? "" : "s"
                    let names = ["kg":"kilogram"+plural,"km":"kilometer"+plural,"km/h":"kilometer"+plural+" per hour",
                                 "°C":"degree"+plural+" Celsius","%":"percent"]
                    if let name = names[String(input[u])] { result.replaceCharacters(in:match.range,with:String(input[n])+" "+name) }
                }
            }
            return result.length == 0 ? "" : pronounce(result as String,uk)
        }
        var start = text.startIndex, spoken = ""
        for match in literal.matches(in:text,range:NSRange(start...,in:text)) {
            guard let r = Range(match.range,in:text) else { continue }
            spoken += ordinary(String(text[start..<r.lowerBound])) + text[r]
            start = r.upperBound
        }
        return spoken + ordinary(String(text[start...]))
    }
}
