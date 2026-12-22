// Voice out (AVSpeechSynthesizer) and voice in (SpeechAnalyzer, on-device).
import AVFoundation
import os
import Speech

// MARK: - Speaking

// Turns reply text into speakable sentences as it streams in. Code is never read aloud,
// and long replies are cut off: the full text stays in the bubble.
struct SpeechFilter {
    private var pending = "", inCode = false, spoken = 0, cut = false
    let budget = 420

    mutating func reset() { pending = ""; inCode = false; spoken = 0; cut = false }
    // A reply in parts (the morning briefing, a topic each): the length is counted for each part, never across them.
    mutating func newPart() { spoken = 0; cut = false }
    var cutShort: Bool { cut }      // some of it went unsaid: the rest is only on screen

    mutating func feed(_ delta: String) -> [String] {
        pending += delta
        var out: [String] = []
        while let end = Self.boundary(in: pending) {
            let piece = String(pending[..<end])
            pending.removeSubrange(..<end)
            out += take(piece)
        }
        // A complete sentence already available needs no extra split. Try just
        // the opening of a still-streaming reply, including after an empty line.
        if spoken == 0, !inCode, delta.contains(" "), let end = Self.opening(in: pending) {
            let piece = String(pending[..<end])
            pending.removeSubrange(..<end)
            out += take(piece)
        }
        return out
    }

    // A subset of the natural breaks used by the synthesizer below. More
    // ambiguous words ("so", "where", "and") need the rest of the sentence.
    static let joins = "but|because|while|although|але|проте|оскільки|хоча|щоб"
    private static let pauses = try! NSRegularExpression(
        pattern: #"[,;:] | [—–] |(?<=\S) (?=(?:"# + joins + #") )"#, options: .caseInsensitive)

    private static func opening(in text: String) -> String.Index? {
        guard text.utf8.count >= 19, let last = text.last, !".!?\n".contains(last) else { return nil }
        // Limit work on very long lines. Avoid committing fragments of a link,
        // quoted title, parenthesis or code before markdown cleanup can see it.
        let range = NSRange(text.startIndex..<text.prefix(120).endIndex, in: text)
        for match in pauses.matches(in: text, range: range) {
            guard let pause = Range(match.range, in: text) else { continue }
            let prefix = text[..<pause.lowerBound]
            let join = match.range.length == 1
            guard prefix.count >= (join ? 26 : 18),
                  prefix.split(whereSeparator: { $0.isWhitespace }).count >= (join ? 5 : 2) else { continue }
            if prefix.contains(where: { "`[]()<>«»\"“”".contains($0) }) || prefix.contains("://") { return nil }
            return pause.upperBound
        }
        return nil
    }

    // A tool call can leave a complete first sentence waiting seconds for
    // the space after its punctuation. Never force out a fragment on a timer.
    var completeOpening: Bool {
        guard spoken == 0, !inCode, !cut, pending.count <= 240,
              let last = pending.last, ".!?".contains(last),
              pending.dropLast().last?.isLetter == true,
              pending.contains(" "), !pending.contains(where: { "`[]()<>«»\"“”*/#@_".contains($0) }),
              !pending.contains("://") else { return false }
        return last != "." || !Self.shortened(pending, before: pending.index(before: pending.endIndex))
    }

    var held: String { pending }      // words waiting for the end of their sentence
    mutating func flush() -> [String] {
        let rest = pending; pending = ""
        return take(rest)
    }

    // The end of the first complete line or sentence.
    private static func boundary(in s: String) -> String.Index? {
        var i = s.startIndex
        while i < s.endIndex {
            let next = s.index(after: i)
            if s[i] == "\n" { return next }
            if ".!?".contains(s[i]), next < s.endIndex, s[next] == " ", s[i] != "." || !shortened(s, before: i) { return next }
            i = next
        }
        return nil
    }
    // A dot that ends no sentence: "1." at a line's start, one letter ("м.", "e.g."), or a short abbreviation.
    static let abbreviations: Set<String> = ["etc", "vs", "mr", "mrs", "ms", "dr", "st", "approx", "вул", "ім", "див", "напр", "грн", "тис", "млн", "млрд", "ст", "пор"]
    private static func shortened(_ s: String, before dot: String.Index) -> Bool {
        var start = dot
        while start > s.startIndex, s[s.index(before: start)].isLetter || s[s.index(before: start)].isNumber { start = s.index(before: start) }
        let word = s[start..<dot]
        guard !word.isEmpty else { return false }
        if word.count == 1 && word.first!.isLetter { return true }
        if abbreviations.contains(word.lowercased()) { return true }
        guard word.allSatisfy(\.isNumber) else { return false }
        let before = s[..<start].reversed().drop { $0 == " " || $0 == "\t" }
        return before.first == nil || before.first == "\n"         // a numbered line
    }

    private mutating func take(_ raw: String) -> [String] {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.hasPrefix("```") { inCode.toggle(); return [] }
        if inCode || cut { return [] }
        let text = Self.clean(line)
        guard text.contains(where: \.isLetter) || text.contains(where: \.isNumber) else { return [] }
        if spoken > 0 && spoken + text.count > budget { cut = true; return [Language.pick("The rest is on screen.", "Решта на екрані.")] }
        spoken += text.count
        return [text]
    }

    static func clean(_ s: String) -> String {
        var t = s
        for (pattern, replacement) in [
            (#"\[([^\]]*)\]\([^)]*\)"#, "$1"),          // markdown link: keep its text
            (#"https?://\S+"#, "a link"),
            (#"(?<!\w)(?:~/|/)(?:[\w.\-]+/)+([\w.\-]+)"#, "$1"),  // path: keep the last part
            (#"^\s*(?:[-*•]|#+)\s+"#, ""),
            (#"[`*_#|]"#, ""),
            (#"[\p{Extended_Pictographic}]"#, ""),
        ] {
            t = t.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        return t.trimmingCharacters(in: .whitespaces)
    }
}

// One ordinary conversational answer. Only the audio callbacks advance this position.
// Never retain queued text, notifications, voice samples or raw audio.
struct PlaybackPosition {
    private var tracking = false, streaming = false
    private var completed = "", partial = ""
    private var saved: (until: Date, words: [String: String])?

    mutating func begin() { self = Self(); tracking = true; streaming = true }
    mutating func started(_ text: String) {
        if tracking { partial = String(text.prefix(180)) }
    }
    mutating func finished(_ text: String) {
        guard tracking, !partial.isEmpty else { return }
        completed = String(text.suffix(120)); partial = ""
    }
    mutating func endInput(playing: Bool) {
        streaming = false
        if !playing { drained() }
    }
    mutating func drained() {
        if tracking && !streaming { self = Self() }
    }
    mutating func stop(now: Date = Date()) {
        guard tracking else { return }
        var words: [String: String] = [:]
        if !completed.isEmpty { words["completed"] = completed }
        if !partial.isEmpty { words["partial"] = partial }
        self = Self()
        if !words.isEmpty { saved = (now.addingTimeInterval(90), words) }
    }
    mutating func expire(_ now: Date) {
        if let saved, now >= saved.until { self.saved = nil }
    }
    mutating func take(now: Date = Date()) -> [String: String]? {
        expire(now)
        defer { saved = nil }
        return saved?.words
    }
}

// Each sentence uses its language’s selected voice. A failed piece remains silent.
@MainActor final class Speaker: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let kokoroVoices = ["af_heart", "af_bella", "af_nicole", "bf_emma", "am_michael", "am_fenrir", "am_puck", "bm_george"]
    static let defaultVoice = "kokoro:af_heart"
    // Ukrainian: Supertonic 3 voices (female F, male M), HolosTTS voices (picked from its preset
    // speakers), or an explicit Apple choice.
    static let supertonicVoices = ["F1", "F2", "F4", "M3"]
    // Speaking speed from Settings, kept for each character as its voice is: 1 is the
    // voice's own pace. A character never set takes the speed set before speeds were kept apart.
    static var speed: Double { speed(of: CharacterText.chosenId) }
    static func speed(of id: String) -> Double {
        let own = (UserDefaults.standard.dictionary(forKey: "speechSpeeds")?[id] as? NSNumber)?.doubleValue
        let v = own ?? UserDefaults.standard.double(forKey: "speechSpeed")
        return v.isFinite && v > 0 ? v : 1
    }
    static func setSpeed(_ v: Double, of id: String) {
        var all = UserDefaults.standard.dictionary(forKey: "speechSpeeds") ?? [:]; all[id] = v
        UserDefaults.standard.set(all, forKey: "speechSpeeds")
    }
    static let holosVoices = ["Speaker_1", "Speaker_12", "Speaker_21", "Speaker_26", "Speaker_30", "Speaker_34", "Speaker_43", "Speaker_67", "Speaker_84"]
    // Their voices measured: under 130 Hz for these, 195 to 220 Hz for the others.
    nonisolated static let holosMale: Set<String> = ["Speaker_1", "Speaker_21", "Speaker_34", "Speaker_84"]
    static func holosLabel(_ v: String) -> String { "Holos " + (holosMale.contains(v) ? "M" : "F") + v.replacingOccurrences(of: "Speaker_", with: "") }
    // The voice models: voices/ in the real data folder, even under test (large files that are only read), where
    // setup.sh puts them; CA_VOICES names another place. The speech helper is told the same folder.
    nonisolated static var voicesFolder: String {
        ProcessInfo.processInfo.environment["CA_VOICES"] ?? Setup.modelFolder("voices").path
    }
    // HolosTTS is there only after setup.sh --holos fetched it.
    static var holosInstalled: Bool {
        FileManager.default.fileExists(atPath: voicesFolder + "/holos/decoder.onnx") && FileManager.default.fileExists(atPath: voicesFolder + "/stress/stress.tsv")
    }
    static let defaultUkrainianVoice = "supertonic:F2"
    // A voice as a character's text names it: one the pickers offer, or the default (""), which it also
    // is when the text names the default itself, written so a copy can undo a character's own voice.
    static func known(_ v: String, ukrainian: Bool) -> String {
        guard !v.isEmpty else { return "" }
        let offered = ukrainian
            ? v == "apple" || (v.hasPrefix("supertonic:") && supertonicVoices.contains(String(v.dropFirst(11)))) || (v.hasPrefix("holos:") && holosInstalled && holosVoices.contains(String(v.dropFirst(6))))
            : (v.hasPrefix("kokoro:") && kokoroVoices.contains(String(v.dropFirst(7)))) || (!v.contains(":") && voices.contains { $0.identifier == v })
        return offered && v != (ukrainian ? defaultUkrainianVoice : defaultVoice) ? v : ""
    }
    // What Settings writes for a voice picked over the character's own: the default spelt out when its own text names another.
    static func written(_ picked: String, over own: String, ukrainian: Bool) -> String {
        picked.isEmpty && !known(own, ukrainian: ukrainian).isEmpty ? (ukrainian ? defaultUkrainianVoice : defaultVoice) : picked
    }
    @MainActor static var characterVoice: String { known(CharacterText.chosen["voice"], ukrainian: false) }
    @MainActor static var characterVoiceUk: String { known(CharacterText.chosen["voiceUk"], ukrainian: true) }

    private let synth = AVSpeechSynthesizer()
    private let kokoro = NodeHelper(script: "speak.mjs", dirKey: "CATTSDir", dirVariable: "CA_TTS_DIR", logName: "speech.log")
    private var filter = SpeechFilter()
    var playback = PlaybackPosition()
    private var playingText: String?
    private var applePlaying: ObjectIdentifier?

    // Attach to each actual language run / synthesis piece, after splitting.
    private func playbackCue(_ text: String, reply: Bool, timed: Bool, cue: (() -> Void)?) -> (() -> Void)? {
        guard reply || timed else { return cue }
        return { [weak self] in
            if timed { self?.phase("playback") }
            if reply {
                self?.playingText = text
                self?.playback.started(text)
            }
            cue?()
        }
    }
    // Monotonic counters let the news queue check actual playback, including when
    // a streamed reply finished playing before its final tool acknowledgement.
    private(set) var audioProgress = AudioProgress()
    private func endedPiece(_ success: Bool) {
        if success { audioProgress.finished += 1 } else { audioProgress.failed += 1 }
        if success, let playingText { playback.finished(playingText) }
        playingText = nil
    }
    // Pieces to speak, in order. The sound of each comes from the speech helper through its pipe and is
    // held here until played: it is never a file.
    private var queue: [(id: Int, text: String, audio: Data?, failed: Bool, engine: String, expectedVoice: String, apple: AVSpeechSynthesisVoice?, prepared: String?, timed: Bool, cue: (() -> Void)?, request: [String: Any]?)] = []
    private var nextCue: (() -> Void)?
    private var appleCues: [ObjectIdentifier: () -> Void] = [:]
    private var player: AVAudioPlayer?
    // What Apple's voice was given and hasn't finished. Its own isSpeaking turns true only a moment after speak(), so a piece
    // ready meanwhile played over it (a Ukrainian and an English voice at once).
    private var appleSaying = Set<ObjectIdentifier>()
    var appleTalking: Bool { !appleSaying.isEmpty || synth.isSpeaking }
    var bothTalking: Bool { player?.isPlaying == true && synth.isSpeaking }    // for the self-test: two voices at once
    private var appleQuietSince: Date?
    private var nextId = 0, isSpeaking = false, ready = false, lastPiece = 0
    var volume: Float = 1                      // 0 in tests
    var muted = false                          // during a typed conversation
    var playingSeconds: Double { (player?.duration ?? 0) / Double(player?.rate ?? 1) }   // for the delay test
    // First occurrence per reply. Completion of the model turn can precede playback.
    var onPhase: ((String) -> Void)?
    private var phases = Set<String>()
    func phase(_ name: String) {
        guard let onPhase, phases.insert(name).inserted else { return }
        onPhase(name)
    }
    var onRoute: (([String: Any]) -> Void)?
    private var routeChecks = [Int: VoiceCheck]()
    private func checkedCue(_ id: Int, engine: String?, voice: String?, cue: (() -> Void)?) -> (() -> Void)? {
        guard let check = routeChecks.removeValue(forKey: id) else { return cue }
        return { [weak self] in
            self?.onRoute?(check.playback(engine: engine, voice: voice, at: ProcessInfo.processInfo.systemUptime))
            cue?()
        }
    }
    var onSpoken: ((String, String) -> Void)?  // (voice engine, sentence), for tests
    var onChange: ((Bool) -> Void)?
    private(set) var hushed = false         // true while stop() reports the end: speech was cut off, not finished

    override init() {
        super.init()
        synth.delegate = self
        kokoro.onMessage = { [unowned self] in receive($0) }
        kokoro.onExit = { [unowned self] in
            ready = false
            for i in queue.indices where queue[i].audio == nil && queue[i].prepared == nil { queue[i].failed = true }
            advance()
        }
    }

    static var voices: [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix("en") && $0.gender == .female
                && !$0.identifier.contains("eloquence") && !$0.identifier.contains("speech.synthesis.voice")
        }.sorted { ($0.quality.rawValue, $1.name) > ($1.quality.rawValue, $0.name) }
    }

    var enabled: Bool { UserDefaults.standard.object(forKey: "speak") as? Bool ?? true }

    // Only an unset preference means the default. Invalid or unavailable choices stay unavailable.
    static func selected(_ uk: Bool) -> (engine: String, voice: String)? {
        let raw = CharacterText.chosen[uk ? "voiceUk" : "voice"]
        let standard = uk ? defaultUkrainianVoice : defaultVoice
        let id = raw.isEmpty ? standard : raw
        guard id == standard || !known(id, ukrainian: uk).isEmpty else { return nil }
        if let colon = id.firstIndex(of: ":") {
            return (String(id[..<colon]), String(id[id.index(after: colon)...]))
        }
        return ("apple", id)
    }

    static var ukrainianVoice: AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "uk-UA" && $0.name == "Lesya" }.max { $0.quality.rawValue < $1.quality.rawValue }
    }
    // By the words most of it is written in: one name in the other script doesn't change the voice; even, or none, the setting.
    // Words, not letters: English names are long ("Thinking Machines") and Ukrainian's small words short ("від", "з"),
    // so counted by letters a Ukrainian clause full of names went to the English voice.
    // What stands in quotes (a meeting's or a file's title) is left out of the count: a Ukrainian sentence naming an English
    // title stays in the Ukrainian voice.
    static func speaksUkrainian(_ whole: String) -> Bool {
        let unquoted = whole.replacingOccurrences(of: #"«[^»]*»|"[^"]*"|“[^”]*”|„[^“”]*[“”]"#, with: " ", options: .regularExpression)
        let text = Language.isCyrillic(unquoted) || hasLatin(unquoted) ? unquoted : whole
        let words = text.split { !$0.isLetter && $0 != "'" && $0 != "ʼ" && $0 != "-" }
        let cyrillic = words.filter { $0.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) } }.count
        let latin = words.filter { $0.unicodeScalars.contains { $0.properties.isAlphabetic && $0.isASCII } && !$0.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) } }.count
        // A Ukrainian introduction can contain a long product name or a list of Latin terms.
        if cyrillic > 0, let first = words.first, Language.isCyrillic(String(first)) { return true }
        if Language.isUkrainian && cyrillic >= 2 { return true }
        return cyrillic == latin ? Language.isUkrainian : cyrillic > latin
    }
    static func hasLatin(_ text: String) -> Bool { text.range(of: "\\p{Latin}", options: .regularExpression) != nil }

    // The text cut where its language changes, sentence by sentence (English read by the
    // Ukrainian voice). A sentence with no letters goes with the one before it.
    static func languageRuns(_ text: String) -> [(text: String, ukrainian: Bool)] {
        let sentences = text.replacingOccurrences(of: #"(?<=[.!?…])\s+|\n+"#, with: "\u{0}", options: .regularExpression).split(separator: "\u{0}").map(String.init)
        var runs: [(text: String, ukrainian: Bool)] = []
        for sentence in sentences where !sentence.trimmingCharacters(in: .whitespaces).isEmpty {
            let lettered = Language.isCyrillic(sentence) || hasLatin(sentence)
            let ukrainian = lettered ? speaksUkrainian(sentence) : runs.last?.ukrainian ?? Language.isUkrainian
            if let last = runs.last, last.ukrainian == ukrainian { runs[runs.count - 1].text += " " + sentence } else { runs.append((sentence, ukrainian)) }
        }
        return runs
    }

    func warmUp() {
        guard enabled, let model = Self.selected(Language.isUkrainian), model.engine != "apple",
              (try? kokoro.start()) != nil else { return }
        kokoro.send(["warm": model.engine])
    }

    func languageChanged() {
        stop(); kokoro.discard(); ready = false
        warmUp()
    }
    func shutDown() { stop(); kokoro.stop() }

    // "always" is for alerts, which are heard even during a typed conversation.
    var pronounce: (String,Bool) -> String = { text,_ in text }
    func say(_ text: String, always: Bool = false, reply: Bool = false, ukrainian: Bool? = nil, cue: (() -> Void)? = nil) {
        guard enabled, always || !muted, !text.isEmpty else { return }
        // Each language in a voice of its own: a reply that changes language is said in parts, in order.
        let runs = ukrainian.map { [(text: text, ukrainian: $0)] } ?? Self.languageRuns(text)
        if runs.count > 1 { for (index, run) in runs.enumerated() { say(run.text, always: always, reply: reply, cue: index == 0 ? cue : nil) }; return }
        if !always { phase("phrase") }
        let uk = runs.first?.ukrainian ?? Language.isUkrainian
        let started = ProcessInfo.processInfo.systemUptime
        guard let model = Self.selected(uk) else {
            audioProgress.failed += 1
            onRoute?(["event": "voice route", "kind": uk ? "uk" : "en", "outcome": "unavailable"])
            return
        }
        let check = onRoute != nil && UsageLog.enabled
            ? VoiceCheck(uk: uk, engine: model.engine, voice: model.voice, start: started) : nil
        if model.engine == "apple" {
            guard let voice = uk ? Self.ukrainianVoice : AVSpeechSynthesisVoice(identifier: model.voice)
            else { audioProgress.failed += 1; return }
            let prepared = SpeechPreparation.prepare(text, uk: uk, pronounce: pronounce)
            let spell = uk && (Self.hasLatin(prepared) || prepared.contains(where: \.isNumber))
            if spell && (try? kokoro.start()) == nil { audioProgress.failed += 1; return }
            nextId += 1
            routeChecks[nextId] = check
            let request: [String: Any]? = spell ? ["id": nextId, "text": prepared, "engine": "spell-uk"] : nil
            queue.append((nextId, text, nil, false, "apple", model.voice, voice, spell ? nil : prepared, !always,
                          playbackCue(text, reply: reply, timed: !always, cue: cue), request))
            advance()
            return
        }
        guard (try? kokoro.start()) != nil else { audioProgress.failed += 1; return }
        // After a silence, the first piece is short so she starts soon. Each later one may be longer,
        // because it is generated while the one before it plays.
        if queue.isEmpty && player == nil { lastPiece = 0 }
        for (index, piece) in Self.pieces(text, previous: lastPiece).enumerated() {
            let breaksSilence = lastPiece == 0
            lastPiece = piece.count
            nextId += 1
            let id = nextId
            if index == 0 { routeChecks[id] = check }
            var request = Self.request(id: id, text: SpeechPreparation.prepare(piece, uk: uk, pronounce: pronounce), engine: model.engine, voice: model.voice)
            if breaksSilence { request["first"] = true }
            queue.append((id, piece, nil, false, model.engine, model.voice, nil, nil, !always,
                          playbackCue(piece, reply: reply, timed: !always, cue: index == 0 ? cue : nil), request))
        }
        fillWindow()
        update()
    }

    // Only the opening is needed before playback. Keep at most two further
    // pieces ready while speaking. Late text stays local and can be dropped on stop.
    var waitingForSynthesis: Int { queue.filter { $0.request != nil }.count }
    private func fillWindow() {
        let ahead = player != nil || appleTalking ? 2 : 1
        for i in 0..<min(ahead, queue.count) {
            guard let request = queue[i].request, !queue[i].failed else { continue }
            let id = queue[i].id, timeout = ready ? 15 : 40
            queue[i].request = nil
            kokoro.send(request)
            // Only a dispatched piece can time out, never one waiting behind playback.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                guard let self, let index = self.queue.firstIndex(where: { $0.id == id }),
                      self.queue[index].audio == nil, self.queue[index].prepared == nil else { return }
                self.queue[index].failed = true
                self.advance()
            }
        }
    }

    // Kokoro makes no sound until a whole piece is generated (about a third of a second of work per
    // second of speech), so text is cut into pieces. The first is short, so she starts soon. Each
    // next one is at most 1.7 times the one before: it is generated while that one plays.
    static func pieces(_ text: String, previous: Int = 0) -> [String] {
        var rest = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines)), out: [String] = []
        // Keep the focus and question mark in the same Ukrainian synthesis
        // request. Long replies still use the normal streaming limits.
        if rest.count <= 96, rest.last == "?", Language.isCyrillic(String(rest)),
           !rest.dropLast().contains(where: { ".!?".contains($0) }) { return [String(rest)] }
        var last = previous
        while !rest.isEmpty {
            let limit = last == 0 ? 45 : min(300, max(60, last * 17 / 10))
            if rest.count <= limit + limit / 4 { out.append(String(rest)); break }
            let cut = Self.cut(rest, limit: limit, opening: last == 0)
            let piece = rest[..<cut].trimmingCharacters(in: .whitespaces)
            out.append(piece); last = piece.count
            rest = rest[cut...].drop { $0 == " " }
        }
        return out.filter { !$0.isEmpty }
    }

    // Where the next piece should start.
    private static func cut(_ text: Substring, limit: Int, opening: Bool) -> String.Index {
        // The best natural pause: the last one inside the limit, else the first one soon after it.
        func pauses(_ pattern: String) -> [(length: Int, index: String.Index)] {
            let s = String(text)
            let regex = try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
            return regex.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap {
                guard let r = Range($0.range, in: s) else { return nil }
                let length = s.distance(from: s.startIndex, to: r.upperBound)
                return length >= 12 && length < s.count - 8 ? (length, text.index(text.startIndex, offsetBy: length)) : nil
            }
        }
        let punctuation = pauses(#"[,;:](?= )|[.!?](?= )| [—–](?= )"#)
        // Only words that open a new clause: cutting before "and" can split a phrase such as
        // "Hong Kong and American".
        let joining = pauses(#"(?<=\S)(?= (?:"# + SpeechFilter.joins + #"|which|who|where|when|so|тому|який|яка|яке|які|де|коли) )"#)
        // Prefer the first substantial clause on a long opening, without
        // splitting a short sentence or introducing a new kind of pause.
        if opening, let early = punctuation.first(where: { (24...limit).contains($0.length) }) {
            return early.index
        }
        // Punctuation first, even a little past the limit: it is where a voice pauses anyway.
        for list in [punctuation, joining] {
            if let best = list.last(where: { $0.length <= limit }) { return best.index }
            if let soon = list.first(where: { $0.length <= limit * 3 / 2 }) { return soon.index }
        }
        // No natural pause: break between words, but not so early that it sounds chopped.
        let head = text.prefix(max(limit, 60))
        return head.lastIndex(of: " ") ?? head.endIndex
    }

    func sayInItsLanguage(_ text: String) { say(text) }

    private func sayWithApple(_ text: String, voice: AVSpeechSynthesisVoice, cue: (() -> Void)?) {
        let u = AVSpeechUtterance(string: text)
        let ukrainian = voice.language == "uk-UA"
        u.voice = voice
        u.rate = min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * (ukrainian ? 1.0 : 1.03) * Float(Self.speed))
        u.volume = volume
        appleSaying.insert(ObjectIdentifier(u))
        appleCues[ObjectIdentifier(u)] = cue
        synth.speak(u)
        onSpoken?("apple", text)
        update(starting: true)
    }

    #if SELFTEST
    func simulateSpeechFailure(_ audio: Data?, voice: String = "F2") {
        nextId += 1
        queue.append((nextId, "Test", nil, false, "supertonic", "F2", nil, nil, false, nil, nil))
        var result: [String: Any] = ["id": nextId, "engine":"supertonic", "voice":voice]
        if let audio { result["audio"] = audio.base64EncodedString() }
        receive(result)
    }
    #endif
    private func receive(_ m: [String: Any]) {
        if m["ready"] as? Bool == true { ready = true; return }
        guard let id = m["id"] as? Int else { return }
        guard let i = queue.firstIndex(where: { $0.id == id }), !queue[i].failed else { return }   // cancelled meanwhile
        if queue[i].apple != nil {
            if let words = m["prepared"] as? String, !words.isEmpty, !Self.hasLatin(words) {
                queue[i].prepared = words
            } else { queue[i].failed = true }
        } else if m["engine"] as? String == queue[i].engine, m["voice"] as? String == queue[i].expectedVoice,
                  let audio = (m["audio"] as? String).flatMap({ Data(base64Encoded: $0) }), !audio.isEmpty {
            queue[i].audio = audio
            let cue = checkedCue(id, engine: m["engine"] as? String, voice: m["voice"] as? String, cue: queue[i].cue)
            queue[i].cue = cue
            if i == 0 && queue[i].timed && !phases.contains("playback") { phase("buffer") }
        } else { queue[i].failed = true }
        advance()
    }

    // Supertonic made to speak faster swallows sounds (at 1.3 it lost a word in three sentences, at its own
    // pace one in twenty-four, heard back by Whisper). So it speaks at its own pace and the Settings speed is the player's,
    // with the pitch kept. The other voices take the speed themselves, as nothing was found wrong with them.
    static func playedFaster(_ engine: String) -> Bool { engine == "supertonic" && speed != 1 }
    static func request(id: Int, text: String, engine: String, voice: String) -> [String: Any] {
        ["id": id, "text": text, "engine": engine, "voice": voice, "speed": playedFaster(engine) ? 1.0 : speed]
    }
    static func player(_ audio: Data, engine: String) -> AVAudioPlayer? {
        guard let p = try? AVAudioPlayer(data: audio) else { return nil }
        if playedFaster(engine) { p.enableRate = true; p.rate = Float(min(1.6, max(0.7, speed))) }
        return p
    }
    // Plays the next sentence once it is ready, keeping the original order.
    private func advance() {
        while player == nil && !appleTalking, let first = queue.first {
            if first.failed {
                routeChecks[first.id] = nil
                queue.removeFirst()
                audioProgress.failed += 1
            } else if let voice = first.apple, let words = first.prepared {
                queue.removeFirst()
                let cue = checkedCue(first.id, engine: "apple", voice: voice.language == "uk-UA" ? voice.language : voice.identifier, cue: first.cue)
                sayWithApple(words, voice: voice, cue: cue)
            } else if let audio = first.audio {
                queue.removeFirst()
                guard let p = Self.player(audio, engine: first.engine) else { audioProgress.failed += 1; continue }
                stalledSince = nil; p.delegate = self; p.volume = volume; player = p
                guard p.play() else { player = nil; audioProgress.failed += 1; continue }
                first.cue?()
                onSpoken?(first.engine, first.text)
            } else { break }
        }
        fillWindow()
        update()
    }

    // "Speaking" covers sentences still being generated, so the microphone stays closed between them.
    private func update(starting: Bool = false) {
        let now = starting || !queue.isEmpty || player != nil || appleTalking
        if !now { playback.drained() }
        if now != isSpeaking { isSpeaking = now; onChange?(now) }
    }

    static let silentTooLong = 90.0, playerStalled = 3.0
    private var stalledSince: Date?, quietSince: Date?

    // If playback never reports its end, "speaking" would keep the microphone closed for ever.
    func heal(now: Date) {
        guard isSpeaking else { stalledSince = nil; quietSince = nil; return }
        if let player, !player.isPlaying {
            let since = stalledSince ?? now; stalledSince = since
            if now.timeIntervalSince(since) > Self.playerStalled { endedPiece(false); self.player = nil; stalledSince = nil; advance() }
        } else { stalledSince = nil }
        // Apple's voice given something but silent: a lost end report would keep it "speaking" for ever.
        if !appleSaying.isEmpty && !synth.isSpeaking {
            let since = appleQuietSince ?? now; appleQuietSince = since
            if now.timeIntervalSince(since) > Self.playerStalled { endedPiece(false); applePlaying = nil; appleSaying = []; appleCues.removeAll(); appleQuietSince = nil; advance() }
        } else { appleQuietSince = nil }
        // Nothing audible for this long, whatever is queued: give up on it.
        if player == nil && !appleTalking {
            let since = quietSince ?? now; quietSince = since
            if now.timeIntervalSince(since) > Self.silentTooLong { quietSince = nil; stop() }
        } else { quietSince = nil }
    }

    func newReply() { stop(); filter.reset(); lastPiece = 0 }
    func newPart() { nextCue = nil; filter.newPart() }
    func cueNextPhrase(_ action: @escaping () -> Void) {
        flush()
        nextCue = action
    }
    private func speakFiltered(_ pieces: [String]) {
        for piece in pieces where !piece.isEmpty {
            let cue = nextCue
            nextCue = nil
            say(piece, reply: true, cue: cue)
        }
    }
    var cutShort: Bool { filter.cutShort }
    private var openingWait: Task<Void, Never>?
    func feed(_ delta: String) {
        guard !delta.isEmpty else { return }
        openingWait?.cancel()
        speakFiltered(filter.feed(delta))
        guard filter.completeOpening else { return }
        openingWait = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            guard !Task.isCancelled, let self, self.filter.completeOpening else { return }
            self.flush()
        }
    }
    func flush() {
        openingWait?.cancel(); openingWait = nil
        speakFiltered(filter.flush())
    }
    var heldWords: String { filter.held }

    func stop() {
        if isSpeaking { audioProgress.failed += 1 }
        stalledSince = nil; appleQuietSince = nil; quietSince = nil
        playback.stop(); playingText = nil; applePlaying = nil
        openingWait?.cancel(); openingWait = nil
        _ = filter.flush()
        if nextId > 0 { kokoro.send(["cancel": nextId]) }
        routeChecks.removeAll()
        queue = []
        player?.stop(); player = nil
        onPhase = nil; phases.removeAll()
        appleSaying = []; appleCues.removeAll(); nextCue = nil
        synth.stopSpeaking(at: .immediate)
        isSpeaking = false
        hushed = true; onChange?(false); hushed = false
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        audioPlayerDidFinishPlaying(player, successfully: false)
    }
    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully ok: Bool) {
        let finished = ObjectIdentifier(p)
        Task { @MainActor in
            if let current = player, ObjectIdentifier(current) == finished { endedPiece(ok); player = nil; advance() }
        }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) {
        let id = ObjectIdentifier(u)
        Task { @MainActor in
            guard appleSaying.contains(id) else { return }
            applePlaying = id
            appleCues.removeValue(forKey: id)?()
        }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        let done = ObjectIdentifier(u)
        Task { @MainActor in
            guard appleSaying.remove(done) != nil else { advance(); return }
            if applePlaying == done { endedPiece(true); applePlaying = nil }
            else { audioProgress.failed += 1 }
            appleCues[done] = nil; advance()
        }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        let done = ObjectIdentifier(u)
        Task { @MainActor in
            guard appleSaying.remove(done) != nil else { advance(); return }
            if applePlaying == done { endedPiece(false); applePlaying = nil }
            else { audioProgress.failed += 1 }
            appleCues[done] = nil; advance()
        }
    }
}

// MARK: - Wake phrase

enum WakePhrase {
    // "Hey Buddy", or «Жучок» in Ukrainian, with the ways a transcriber
    // tends to spell them. "Buddy" is an everyday word, so its greeting is required: talking *about* a
    // buddy doesn't wake it. «Жучку» (calling him) needs none, nor «Жучок» at the very start; anywhere
    // else «Жучок» needs a greeting. It may come anywhere: after other talk the transcriber often adds
    // no full stop. "OK" is not a greeting here, by design.
    // Built from the names in Settings, and built again when they change.
    nonisolated(unsafe) private static var built: (key: String, english: NSRegularExpression, ukrainian: NSRegularExpression)?
    private static var patterns: (english: NSRegularExpression, ukrainian: NSRegularExpression) {
        let key = Persona.name + "|" + Persona.nameUk
        if let b = built, b.key == key { return (b.english, b.ukrainian) }
        let english = ([Persona.name.lowercased()] + (Persona.name.lowercased() == "buddy" ? ["buddie", "budy", "baddy", "bady", "birdie"] : []))
            .map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        let uk = Persona.vocatives(Persona.nameUk).map { NSRegularExpression.escapedPattern(for: $0) }
        let called = uk.dropFirst().joined(separator: "|"), bare = uk[0]
        let e = try! NSRegularExpression(pattern: #"\b(?:hey|hay|hi|hello)[\s,.\-]*(?:"# + english + #")\b[\s,.!?:;\-]*"#, options: .caseInsensitive)
        let u = try! NSRegularExpression(pattern: #"(?<![\p{L}])(?:(?:привіт|гей|хей|агов)[\s,.\-]*(?:"# + uk.joined(separator: "|") + ")" + (called.isEmpty ? "" : "|" + called) + #"|^\s*"# + bare + #")(?![\p{L}])[\s,.!?:;\-]*"#, options: .caseInsensitive)
        built = (key, e, u)
        return (e, u)
    }

    // What follows the last wake phrase, or nil if it wasn't said. Anything before it is ignored.
    static func command(in text: String) -> String? {
        let all = NSRange(text.startIndex..., in: text)
        let p = patterns
        let matches = p.english.matches(in: text, range: all) + p.ukrainian.matches(in: text, range: all)
        guard let match = matches.max(by: { $0.range.location < $1.range.location }), let r = Range(match.range, in: text) else { return nil }
        return String(text[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // For Whisper's text of an utterance already known to open with the wake phrase, however it
    // spelled it: the greeting and the one word after it go.
    static func afterWake(_ text: String) -> String {
        if let rest = command(in: text) { return rest }
        return text.replacingOccurrences(of: #"^\s*(?:hey|hay|hi|hello|привіт|привет|гей|хей|агов)[\s,.!\-]+\p{L}+(?:[,.!?:;\-]+\s*|\s*$)"#, with: "", options: [.regularExpression, .caseInsensitive])
    }

    // The one spoken stop, a reflex beside Esc: the word by itself, in each language (and the assistant's name with
    // it). Everything else, goodbyes included, goes to the conversation, which judges when it is over.
    static let stopWords: Set<String> = ["stop", "стоп"]
    static func isStop(_ said: String) -> Bool {
        let words = said.lowercased().split { !$0.isLetter }.map(String.init).filter { !Set(Persona.spellings.map { $0.lowercased() }).contains($0) }
        return words.count == 1 && stopWords.contains(words[0])
    }

    // Hesitation sounds the transcriber picks up; never sent as a request.
    static func isNoise(_ text: String) -> Bool {
        let words = text.lowercased().split { !$0.isLetter && !$0.isNumber }
        return words.allSatisfy { ["um", "uh", "uhm", "hmm", "hm", "mm", "mhm", "ah", "eh", "oh", "er", "ем", "емм", "мм", "ммм", "гм", "ой", "а", "е", "ее"].contains(String($0)) }
    }
}

// MARK: - Listening

// Feeds audio to Apple's on-device transcriber. Nothing is recorded to disk or sent anywhere.
// When sound last came from the microphone. Written on the audio thread.
final class Pulse: Sendable {
    enum Health { case normal, missing, zeroes }
    private struct State: Sendable {
        var last = 0.0
        var zeroSince: Double?
    }
    private let state = OSAllocatedUnfairLock(initialState: State())
    func beat(zero: Bool = false, now: Double = ProcessInfo.processInfo.systemUptime) {
        state.withLock {
            $0.last = now
            $0.zeroSince = zero ? ($0.zeroSince ?? now) : nil
        }
    }
    func health(now: Double = ProcessInfo.processInfo.systemUptime) -> Health {
        state.withLock {
            if now - $0.last > 2.5 { return .missing }
            if let since = $0.zeroSince, now - since >= 8 { return .zeroes }
            return .normal
        }
    }
}

// What happened to the microphone, for finding faults. Never anything that was said.
enum EarsLog {
    static func note(_ line: String) {
        let url = Setup.log("ears.log")
        let entry = Data("\(ISO8601DateFormatter().string(from: Date())) \(line)\n".utf8)
        keep(url, under: 200_000)
        if let handle = try? FileHandle(forWritingTo: url) { _ = try? handle.seekToEnd(); try? handle.write(contentsOf: entry); try? handle.close() }
        else { FileManager.default.createFile(atPath: url.path, contents: entry, attributes: [.posixPermissions: 0o600]) }
    }

    // A log that has grown too big becomes "<name>.1" (replacing the one before), so the latest
    // history is always there.
    static func keep(_ url: URL, under most: Int) {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        guard size >= most else { return }
        let old = url.appendingPathExtension("1")
        try? FileManager.default.removeItem(at: old)
        try? FileManager.default.moveItem(at: url, to: old)
    }
}

// How often the audio engine may be restarted: a device that changes without end is not chased.
struct AudioRestarts {
    static let most = 5, within = 10.0
    private var times: [Double] = []

    mutating func allow(now: Double) -> Bool {
        times.removeAll { now - $0 > Self.within }
        guard times.count < Self.most else { return false }
        times.append(now)
        return true
    }
}

@MainActor final class Listener {
    private var pulse = Pulse(), recogniserEnded = false
    private(set) var memory = AudioMemory()       // a new one each time the microphone opens

    // Why the open microphone no longer works, or nil while it does. It delivers sound all the time,
    // also in a silent room, so a gap means it has stopped.
    var fault: String? {
        guard let engine else { return "not open" }
        if !engine.isRunning { return "the audio engine stopped" }
        switch pulse.health() {
        case .missing: return "no input buffers"
        case .zeroes: return "input buffers contain only zeros"
        case .normal: break
        }
        return recogniserEnded ? "the recogniser stopped" : nil
    }
    private var engine: AVAudioEngine?
    private var wanted: AVAudioFormat?          // what the transcriber takes
    private var watching: NSObjectProtocol?
    private var restarts = AudioRestarts()
    private let route = RouteRecovery()
    private var stillWanted: @MainActor () -> Bool = { false }
    private var analyzer: SpeechAnalyzer?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var results: Task<String, Error>?, wakeResults: Task<String, Error>?
    var hearsEnglishWake: Bool { wakeResults != nil }

    // Apple has two on-device recognisers: the newer one has no Ukrainian, the dictation one does.
    private static func recognizer(_ onText: @escaping @MainActor (String) -> Void)
        -> (module: any SpeechModule, listen: @MainActor () -> Task<String, Error>) {
        if Language.isUkrainian {
            let t = DictationTranscriber(locale: Language.speechLocale, preset: .progressiveLongDictation)
            return (t, { collect(t, onText) })
        }
        let t = SpeechTranscriber(locale: Language.speechLocale, preset: .progressiveTranscription)
        return (t, { collect(t, onText) })
    }

    // In Ukrainian, Apple's recogniser may leave an English name out altogether: "Hey Buddy" comes
    // through as «Гей». So while listening in Ukrainian, Apple's English recogniser hears
    // the same sound, only to notice the wake phrase. Nil if its model isn't on this Mac (none is
    // downloaded for this).
    private static func wakeEar() async -> SpeechTranscriber? {
        guard Language.isUkrainian else { return nil }
        let english = Locale(identifier: "en_US")
        guard await SpeechTranscriber.installedLocales.contains(where: { $0.identifier(.bcp47) == english.identifier(.bcp47) }) else { return nil }
        let ear = SpeechTranscriber(locale: english, preset: .progressiveTranscription)
        if await AssetInventory.status(forModules: [ear]) != .installed {
            // Already on this Mac: registering it with this app downloads nothing new.
            try? await AssetInventory.assetInstallationRequest(supporting: [ear])?.downloadAndInstall()
        }
        return await AssetInventory.status(forModules: [ear]) == .installed ? ear : nil
    }

    private static func installedHere() async -> Bool {
        let wanted = Language.speechLocale.identifier(.bcp47)
        let locales = Language.isUkrainian ? await DictationTranscriber.installedLocales : await SpeechTranscriber.installedLocales
        return locales.contains { $0.identifier(.bcp47) == wanted }
    }

    static func modelInstalled() async -> Bool {
        let module = recognizer { _ in }.module
        if await AssetInventory.status(forModules: [module]) == .installed { return true }
        // Already on this Mac but not yet registered to this app: registering it downloads nothing new.
        guard await installedHere() else { return false }
        try? await downloadModel()
        return await AssetInventory.status(forModules: [recognizer { _ in }.module]) == .installed
    }

    // Downloads Apple's speech model. Only ever called from the Download button.
    static func downloadModel() async throws {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [recognizer { _ in }.module]) {
            try await request.downloadAndInstall()
        }
    }

    private static func context() -> AnalysisContext {
        let c = AnalysisContext()
        c.contextualStrings[.general] = Language.isUkrainian ? ["Привіт, " + (Persona.vocatives(Persona.nameUk).dropFirst().first ?? Persona.nameUk), Persona.nameUk, "Hey " + Persona.name, "Obsidian"] : ["Hey " + Persona.name, Persona.name, "Obsidian"]
        return c
    }

    // Collects finished phrases; the unfinished tail is shown live and replaced as it firms up.
    private static func collect(_ t: SpeechTranscriber, _ onText: @escaping @MainActor (String) -> Void) -> Task<String, Error> {
        Task { @MainActor in
            var final = "", tail = ""
            for try await r in t.results {
                let piece = String(r.text.characters)
                if r.isFinal { final += piece; tail = ""; onText(final) } else { tail = piece; onText(final + piece) }
            }
            return final + tail
        }
    }

    private static func collect(_ t: DictationTranscriber, _ onText: @escaping @MainActor (String) -> Void) -> Task<String, Error> {
        Task { @MainActor in
            var final = "", tail = ""
            for try await r in t.results {
                let piece = String(r.text.characters)
                if r.isFinal { final += piece; tail = ""; onText(final) } else { tail = piece; onText(final + piece) }
            }
            return final + tail
        }
    }

    // `wakeEar`: also listen for "Hey Buddy" in English (Ukrainian only), needed only when it waits for the wake phrase.
    func start(onText: @escaping @MainActor (String) -> Void, onWake: @escaping @MainActor (String) -> Void = { _ in }, wakeEar: Bool = true, wantedNow: @escaping @MainActor () -> Bool) async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            throw Failure("I need the microphone: System Settings > Privacy & Security > Microphone.")
        }
        let (t, listen) = Self.recognizer(onText)
        var second = wakeEar ? await Self.wakeEar() : nil
        var usable: AVAudioFormat?
        if let ear = second {
            usable = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t, ear])
            if usable == nil { second = nil }
        }
        if usable == nil { usable = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) }
        guard let format = usable else { throw Failure("No usable audio format for speech recognition.") }
        var modules: [any SpeechModule] = [t]
        if let second { modules.append(second) }
        let analyzer = SpeechAnalyzer(modules: modules)
        try await analyzer.setContext(Self.context())
        wakeResults = second.map { Self.collect($0, onWake) }
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        let listening = listen()
        results = listening; recogniserEnded = false
        Task { [weak self] in
            var reason = "ended"
            do { _ = try await listening.value } catch { reason = error.localizedDescription }
            guard let self, results == listening else { return }      // not one that was closed on purpose
            recogniserEnded = true; EarsLog.note("recogniser: " + reason)
        }
        pulse = Pulse(); pulse.beat(); memory = AudioMemory()
        self.analyzer = analyzer; input = continuation; wanted = format; restarts = AudioRestarts()
        do {
            try await analyzer.start(inputSequence: stream)
            guard wantedNow() else { throw CancellationError() }
            stillWanted = wantedNow
            try use(AVAudioEngine())
        } catch {
            await cancel()
            throw error
        }
    }

    // The microphone through this engine, watched for changes of the sound devices: macOS stops the engine when
    // they change, above all when opening the microphone switches a Bluetooth headset into call mode. It is
    // started again at once, so that the first words aren't lost.
    private func use(_ new: AVAudioEngine) throws {
        guard let wanted, let input else { throw Failure("No microphone found.") }
        if let watching { NotificationCenter.default.removeObserver(watching) }
        engine = new
        watching = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: new, queue: .main) { [weak self, weak new] _ in
            MainActor.assumeIsolated {
                guard let self, let new, self.engine === new else { return }
                self.devicesChanged()
            }
        }
        try Self.tap(new, to: wanted, input, pulse, memory)
    }

    // Never inside the notification itself: the engine is still busy with the change then.
    private func devicesChanged(after delay: Double = 0.05) {
        guard let engine else { return }
        route.schedule(after: delay) { [weak self, weak engine] in
            guard let self, let engine, self.stillWanted(),
                  AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
            self.restart(engine)
        }
    }

    private func restart(_ old: AVAudioEngine) {
        guard engine === old, let wanted, let input else { return }       // closed or reopened meanwhile
        guard restarts.allow(now: ProcessInfo.processInfo.systemUptime) else { EarsLog.note("audio devices keep changing: leaving it to the health check"); return }
        old.inputNode.removeTap(onBus: 0)
        old.stop()
        pulse.beat()
        do {
            try Self.tap(old, to: wanted, input, pulse, memory)
            EarsLog.note(String(format: "audio devices changed: restarted, microphone at %.0f Hz", old.inputNode.outputFormat(forBus: 0).sampleRate))
        } catch {
            // The old engine may still give the old format: a new one reads the device afresh.
            do {
                try use(AVAudioEngine())
                EarsLog.note(String(format: "audio devices changed: a new audio engine, microphone at %.0f Hz", engine?.inputNode.outputFormat(forBus: 0).sampleRate ?? 0))
            } catch {
                // The new device may need a moment.
                EarsLog.note("audio devices changed: not ready, trying again")
                devicesChanged(after: 0.3)
            }
        }
    }

    // Whether a tap in this format may go on the microphone: AVFAudio wants the hardware's own rate and channels.
    nonisolated static func tapFits(hardware: AVAudioFormat, tap: AVAudioFormat) -> Bool {
        hardware.sampleRate > 0 && hardware.channelCount > 0 && hardware.sampleRate == tap.sampleRate && hardware.channelCount == tap.channelCount
    }

    // Outside the main actor: the tap runs on the audio thread.
    private nonisolated static func tap(_ engine: AVAudioEngine, to format: AVAudioFormat,
                                        _ continuation: AsyncStream<AnalyzerInput>.Continuation, _ pulse: Pulse, _ memory: AudioMemory) throws {
        let node = engine.inputNode, source = node.outputFormat(forBus: 0)
        guard source.sampleRate > 0 else { throw Failure("No microphone found.") }
        // After a device change (a Bluetooth headset going into call mode) the node can still give the old format.
        // A tap in it makes AVFAudio raise an Objective-C exception, which Swift can't catch; the app
        // once crashed right after one. So no tap until the two agree; restart tries a new engine.
        guard tapFits(hardware: node.inputFormat(forBus: 0), tap: source) else { throw Failure("The microphone is changing.") }
        guard let converter = AVAudioConverter(from: source, to: format) else { throw Failure("No microphone found.") }
        converter.primeMethod = .none        // we convert buffer by buffer: priming would distort each one
        // The same sound in the form that is remembered.
        guard let plain = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(AudioMemory.rate), channels: 1, interleaved: false),
              let remember = AVAudioConverter(from: source, to: plain) else { throw Failure("No microphone found.") }
        remember.primeMethod = .none
        node.installTap(onBus: 0, bufferSize: 4096, format: source) { buffer, _ in
            if let kept = AVAudioPCMBuffer(pcmFormat: plain, frameCapacity: AVAudioFrameCount(Double(buffer.frameLength) * plain.sampleRate / source.sampleRate) + 32) {
                var used = false
                var problem: NSError?
                remember.convert(to: kept, error: &problem) { _, status in
                    if used { status.pointee = .noDataNow; return nil }
                    used = true; status.pointee = .haveData
                    return buffer
                }
                if problem == nil, kept.frameLength > 0, let channel = kept.floatChannelData {
                    let samples = UnsafeBufferPointer(start: channel[0], count: Int(kept.frameLength))
                    pulse.beat(zero: samples.allSatisfy { $0 == 0 })
                    memory.add(Array(samples))
                }
            }
            let capacity = AVAudioFrameCount(Double(buffer.frameLength) * format.sampleRate / source.sampleRate) + 32
            guard let converted = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return }
            var given = false
            var error: NSError?
            converter.convert(to: converted, error: &error) { _, status in
                if given { status.pointee = .noDataNow; return nil }
                given = true; status.pointee = .haveData
                return buffer
            }
            if error == nil && converted.frameLength > 0 { continuation.yield(AnalyzerInput(buffer: converted)) }
        }
        engine.prepare()
        try engine.start()
    }

    // Stops the microphone and throws the transcript away.
    func cancel() async {
        route.cancel()
        stillWanted = { false }
        let old = analyzer, collecting = results, waking = wakeResults
        wakeResults = nil
        if let watching { NotificationCenter.default.removeObserver(watching); self.watching = nil }
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        input?.finish()
        engine = nil; analyzer = nil; input = nil; results = nil
        await old?.cancelAndFinishNow()
        collecting?.cancel()
        waking?.cancel()
    }

    // For testing without a microphone: what the two recognisers make of a recording, set up as live.
    static func transcribeBoth(file url: URL) async throws -> (text: String, wake: String?) {
        let (t, listen) = recognizer { _ in }
        let ear = await wakeEar()
        var modules: [any SpeechModule] = [t]
        if let ear { modules.append(ear) }
        let analyzer = SpeechAnalyzer(modules: modules)
        try await analyzer.setContext(context())
        let results = listen(), waking = ear.map { collect($0) { _ in } }
        try await analyzer.start(inputAudioFile: AVAudioFile(forReading: url), finishAfterFile: true)
        let text = try await results.value
        return (text, try await waking?.value)
    }

    // For testing without a microphone.
    static func transcribe(file url: URL) async throws -> String {
        let (t, listen) = recognizer { _ in }
        let analyzer = SpeechAnalyzer(modules: [t])
        try await analyzer.setContext(context())
        let results = listen()
        try await analyzer.start(inputAudioFile: AVAudioFile(forReading: url), finishAfterFile: true)
        return try await results.value
    }
}

// MARK: - Double tap of a modifier key


// MARK: - Fn (Globe): hold to talk, double tap to type

// Fn on its own, held for a moment: a walkie-talkie (talk while held, sent on release). Fn + Space opens
// the typing line. Only which modifiers are down, whether Space or one of the keys that raise the Fn flag
// by themselves (the arrows, the page keys, the F-keys: CallKey.fnMates) is down, and when a key or click was
// last used are read: never what is typed. Fn with any other key (an arrow, a function key) is neither.
// (A double tap of Fn can't be used: switching the input source on each tap looks like a key press.)
struct FnGesture {
    enum Event: Equatable { case holdStarted, holdEnded, holdCancelled, typeLine }
    static let holdAfter = 0.6
    private var wasDown = false, pressedAt = 0.0, holding = false, spaceUsed = false, mate = false

    // mateDown: a key that raises the Fn flag by itself is down. Once seen, this press of the flag is no call
    // until the flag drops, also if the flag outlives the key or Fn stays down after it.
    mutating func feed(time: Double, fnDown: Bool, spaceDown: Bool, othersDown: Bool, lastOther: Double, mateDown: Bool = false) -> Event? {
        defer { wasDown = fnDown }
        if fnDown && !wasDown { pressedAt = time; spaceUsed = false; mate = false }
        if fnDown && mateDown { mate = true }
        if fnDown && spaceDown && !othersDown && !mate && !spaceUsed {
            spaceUsed = true; holding = false              // a hold under way is dropped: the line replaces it
            return .typeLine
        }
        let clean = !othersDown && !mate && lastOther < pressedAt
        if holding {
            if !clean { holding = false; return .holdCancelled }       // Fn became part of a shortcut
            if !fnDown { holding = false; return .holdEnded }
            return nil
        }
        if fnDown && clean && !spaceUsed && time - pressedAt >= Self.holdAfter { holding = true; return .holdStarted }
        return nil
    }
}

@MainActor final class FnKey {
    private var gesture = FnGesture(), watching: UUID?
    var onEvent: ((FnGesture.Event) -> Void)?
    static var enabled: Bool { UserDefaults.standard.object(forKey: "fnKey") as? Bool ?? true }

    func start() {
        guard watching == nil else { return }
        watching = KeyPoll.shared.add { [weak self] in self?.look() }
    }

    private func look() {
        guard Self.enabled else { return }
        let flags = CGEventSource.flagsState(.combinedSessionState), now = ProcessInfo.processInfo.systemUptime
        let since = [CGEventType.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? .infinity
        // The call key the user chose (Fn unless another is set): see CallKey.
        let key = CallKey.chosen.state(flags: flags) { CGEventSource.keyState(.combinedSessionState, key: $0) }
        if let event = gesture.feed(time: now, fnDown: key.held, spaceDown: CGEventSource.keyState(.combinedSessionState, key: 49),
                                    othersDown: key.others, lastOther: now - since,
                                    mateDown: key.held && CallKey.chosen == .fn && CallKey.fnMates.contains { CGEventSource.keyState(.combinedSessionState, key: $0) }) {
            onEvent?(event)
        }
    }
}

