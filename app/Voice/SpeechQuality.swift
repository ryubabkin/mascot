import Foundation

// A failed service can fall back to the local recogniser. A disputed request
// must never fall through to an actionable transcript from either engine.
enum Recognition: Equatable {
    case heard(String?), review(String)
}

enum SpeechQuality {
    // Only for our mono 16 kHz PCM. Reject sustained, almost flat
    // low energy such as a fan. Never use this to trim a word.
    static func stationary(_ wav: Data) -> Bool {
        guard wav.count >= 44 + 16000, wav.count.isMultiple(of:2) else { return false }
        return wav.withUnsafeBytes { raw in
            var low = Double.infinity, high = 0.0
            for offset in stride(from:44,through:raw.count - 1600,by:1600) {
                var energy = 0.0
                for i in stride(from:offset,to:offset + 1600,by:2) {
                    let x = Double(raw.loadUnaligned(fromByteOffset:i,as:Int16.self))
                    energy += x*x
                }
                low = min(energy,low); high = max(energy,high)
                if high > 800*800*800 || high > low*1.6 { return false }
            }
            return true
        }
    }

    static func loop(_ text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }
        guard words.count >= 9 else { return false }
        for width in 3...min(12,words.count / 3) {
            let tail = words.suffix(width)
            if Set(tail).count > 1 && tail.elementsEqual(words.dropLast(width).suffix(width)) &&
                tail.elementsEqual(words.dropLast(width * 2).suffix(width)) { return true }
        }
        return false
    }

    static func suspect(_ json: [String:Any], text: String?, duration: Double, prompt: String) -> Bool {
        guard let text else { return false }
        let count = text.split(whereSeparator: \.isWhitespace).count
        if !duration.isFinite || duration <= 0 || Double(count) > 9 * duration + 3 || loop(text) { return true }
        if !prompt.isEmpty && Vocabulary.key(text) == Vocabulary.key(prompt) { return true }
        for s in json["segments"] as? [[String:Any]] ?? [] {
            if (s["no_speech_prob"] as? Double ?? 0) >= 0.6 { continue }
            if let start = s["start"] as? Double, let end = s["end"] as? Double {
                if !start.isFinite || !end.isFinite || start < 0 || start >= duration || end < start || end > duration + 0.35 { return true }
            }
            if let p = s["avg_logprob"] as? Double, p < -1.1 { return true }
            if let last = (s["words"] as? [[String:Any]])?.last, let p = last["probability"] as? Double, p < 0.12 { return true }
        }
        return false
    }

    static func conflictingNumbers(_ a: String, _ b: String) -> Bool {
        let lhs = a.split { !$0.isNumber }, rhs = b.split { !$0.isNumber }
        return !lhs.isEmpty && !rhs.isEmpty && lhs != rhs
    }

    // expected: the language last spoken. Given to Whisper it saves one pass over the sound, and a close relative
    // detected needs no second try. Whisper still detects the language: another one is asked for again, so a wrong
    // guess costs time, never words.
    @MainActor static func decode(duration: Double, prompt: String, expected: String? = nil, again: (String) -> Void = { _ in }, spoken: (String) -> Void = { _ in },
                                  request: (String,String) async throws -> [String:Any]) async throws -> Recognition {
        let first = try await request(expected ?? "auto",prompt)
        try Task.checkCancellation()
        let lang = Whisper.language(of:first)
        let initial = Whisper.words(in:first)
        let suspicious = suspect(first, text:initial, duration:duration, prompt:prompt)
        let other = expected.map { $0 != lang.code } ?? lang.askAgain
        guard initial != nil || expected == nil else { return .heard(nil) }
        guard other || suspicious else { spoken(lang.code); return .heard(initial) }
        again(suspicious ? "doubtful" : expected == nil ? "close language" : "other language")
        if other && !suspicious && expected != nil {
            let right = try await request(lang.code,prompt), words = Whisper.words(in:right)
            try Task.checkCancellation()
            if suspect(right,text:words,duration:duration,prompt:prompt) { return .review(words ?? initial ?? "") }
            spoken(lang.code)
            return .heard(words)
        }
        // Language and quality share exactly one unhinted local retry.
        let next: [String:Any]
        do { next = try await request(lang.code,"") }
        catch { if suspicious { return .review(initial ?? "") }; throw error }
        try Task.checkCancellation()
        let final = Whisper.words(in:next)
        let retryLanguage = Whisper.language(of:next)
        if (!retryLanguage.askAgain && retryLanguage.code != lang.code) || suspect(next,text:final,duration:duration,prompt:prompt) ||
            conflictingNumbers(initial ?? "",final ?? "") ||
            (suspicious && initial != final) {
            return .review(initial ?? final ?? "")
        }
        spoken(lang.code)
        return .heard(final)
    }
}

