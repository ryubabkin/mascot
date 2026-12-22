// Understanding English and Ukrainian alike. Apple's recognisers know one language each, so what is
// said to the assistant is also written down by Whisper, running on this Mac. Apple still shows the
// words as they come, notices the wake phrase, and takes over if Whisper can't. The sound is held in
// memory only, and goes nowhere but to the Whisper process this app starts.
import AVFoundation
import os

// MARK: - The sound of what was just said

// The last minute of the microphone as 16 kHz mono, and when a voice was last in it. Written on
// the audio thread.
final class AudioMemory: Sendable {
    static let rate = 16_000
    private static let kept = rate * 60, frame = rate / 10
    private struct State {
        var samples: [Int16] = [], dropped = 0
        var part: [Float] = []
        var floor: Float = 0.02                       // the room's own noise, learnt as it goes
        var voiced: [Int] = []                        // where the frames with a voice in them end
    }
    private let state = OSAllocatedUnfairLock(initialState: State())

    func add(_ new: [Float]) {
        state.withLock { s in
            s.samples += new.map { Int16(max(-1, min(1, $0)) * 32767) }
            s.part += new
            var end = s.dropped + s.samples.count - s.part.count
            while s.part.count >= Self.frame {
                let loud = (s.part.prefix(Self.frame).reduce(0) { $0 + $1 * $1 } / Float(Self.frame)).squareRoot()
                s.part.removeFirst(Self.frame); end += Self.frame
                // The floor drops at once to a quieter sound and rises only slowly, so speech doesn't become "noise".
                s.floor = max(0.0005, min(loud, s.floor * 1.01))
                if loud > max(s.floor * 3.5, 0.008) { s.voiced.append(end) }
            }
            if s.samples.count > Self.kept + Self.rate * 5 {
                let extra = s.samples.count - Self.kept
                s.samples.removeFirst(extra); s.dropped += extra
                s.voiced.removeAll { $0 < s.dropped }
            }
        }
    }

    // A place to cut from, a little before now: speech starts before the first word is recognised.
    func mark(back seconds: Double) -> Int {
        state.withLock { max(0, $0.dropped + $0.samples.count - Int(seconds * Double(Self.rate))) }
    }

    static let samePhrase = 1.0         // voiced frames further apart than this aren't one phrase

    // How much voice there was after the mark, and how long it has been quiet since. Only the latest
    // phrase counts, so that scattered clicks and bumps don't add up to a voice.
    func voice(since mark: Int) -> (heard: Double, quiet: Double) {
        state.withLock { s in
            let after = s.voiced.filter { $0 > mark }
            let now = s.dropped + s.samples.count
            var phrase = 0, previous: Int?
            for end in after {
                if let previous, Double(end - previous - Self.frame) > Self.samePhrase * Double(Self.rate) { phrase = 0 }
                phrase += 1; previous = end
            }
            return (Double(phrase * Self.frame) / Double(Self.rate), Double(now - (after.last ?? mark)) / Double(Self.rate))
        }
    }

    // Everything after the mark, as a WAV file in memory.
    func wav(from mark: Int) -> Data? {
        let cut: [Int16] = state.withLock { s in
            let from = max(0, mark - s.dropped)
            return from < s.samples.count ? Array(s.samples[from...]) : []
        }
        guard cut.count > Self.rate / 4 else { return nil }
        return Self.wav(cut)
    }

    // Only for this class's 16 kHz mono PCM. Use a stricter test than the
    // room-adaptive voice detector. Even one sample above -54 dB invalidates
    // reuse. No new audio is ever cut from the final recognition on a miss.
    static func quietTail(_ wav: Data, from offset: Int) -> Bool {
        guard offset >= 44, offset <= wav.count, offset.isMultiple(of: 2), wav.count.isMultiple(of: 2) else { return false }
        return wav.withUnsafeBytes { raw in
            for i in stride(from: offset, to: raw.count, by: 2) {
                let sample = raw.loadUnaligned(fromByteOffset: i, as: Int16.self)
                if sample < -64 || sample > 64 { return false }
            }
            return true
        }
    }
    static func onlySilenceAdded(to original: Data, final: Data) -> Bool {
        guard original.count > 44, final.count >= original.count,
              final.count - original.count <= rate * 2 else { return false }
        // The WAV header changes length fields. Match every captured PCM byte,
        // including the beginning, in case the rolling buffer advanced.
        return quietTail(final, from: original.count) &&
            final[44..<original.count] == original.dropFirst(44)
    }

    static func wav(_ samples: [Int16]) -> Data {
        var data = Data()
        func text(_ s: String) { data.append(Data(s.utf8)) }
        func number<T: FixedWidthInteger>(_ n: T) { withUnsafeBytes(of: n.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = samples.count * 2
        text("RIFF"); number(UInt32(36 + bytes)); text("WAVEfmt "); number(UInt32(16)); number(UInt16(1)); number(UInt16(1))
        number(UInt32(rate)); number(UInt32(rate * 2)); number(UInt16(2)); number(UInt16(16)); text("data"); number(UInt32(bytes))
        samples.withUnsafeBufferPointer { data.append(Data(buffer: $0)) }
        return data
    }
}

// MARK: - Whisper

// whisper.cpp's own server, so the model is loaded once. It listens only to this Mac, on a port
// picked at random each time, and is stopped after a quiet spell.
@MainActor final class Whisper {
    static let program = Setup.program("whisper-server", key: "whisperServer") ?? "/opt/homebrew/bin/whisper-server"
    // In the real data folder, even under test: a large file that is only read.
    static let model = Setup.modelFolder("whisper").appendingPathComponent("ggml-large-v3-turbo-q5_0.bin").path
    static var installed: Bool { FileManager.default.isExecutableFile(atPath: program) && FileManager.default.fileExists(atPath: model) }
    static var enabled: Bool { (UserDefaults.standard.object(forKey: "whisper") as? Bool ?? true) && installed }
    // How the names are spelled; Whisper takes it as what came before.
    nonisolated static var baseNames: [String] { [Persona.name, Persona.nameUk, "Claude", "Obsidian", "GitHub"] }
    nonisolated static var names: String { Vocabulary.hints(baseNames) }
    static let idleStop = 600.0, patience = 8.0

    private var keeper: Process?, lifeline: Pipe?, port = 0
    private var starting: Task<Bool, Never>?
    private var used = Date()
    private var spoken: String?      // "en" or "uk", as last heard
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.connectionProxyDictionary = [:]             // never through a proxy: the sound stays here
        return URLSession(configuration: c)
    }()

    var running: Bool { keeper?.isRunning == true }

    // Starts the server if needed, and waits until it answers.
    @discardableResult func ready() async -> Bool {
        used = Date()
        if let starting { return await starting.value }
        if running { return true }
        let task = Task { await launch() }
        starting = task
        let ok = await task.value
        starting = nil
        return ok
    }

    private func launch() async -> Bool {
        stop()
        port = Int.random(in: 49_200...64_000)
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        // The shell stops the server when its input closes, so it never outlives the app, however the app ends.
        p.arguments = ["-c", #"exec 3<&0; "$0" "$@" </dev/null >/dev/null 2>&1 & server=$!; { cat <&3 >/dev/null; kill $server 2>/dev/null; } & wait $server"#,
                       Self.program, "-m", Self.model, "--host", "127.0.0.1", "--port", String(port), "-l", "auto"]
        p.standardInput = pipe; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { EarsLog.note("whisper: couldn't start"); return false }
        keeper = p; lifeline = pipe
        let began = Date()
        while Date().timeIntervalSince(began) < 60 && p.isRunning {
            try? await Task.sleep(for: .milliseconds(200))
            var check = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/")!); check.timeoutInterval = 2
            if let (_, reply) = try? await session.data(for: check), (reply as? HTTPURLResponse)?.statusCode == 200, p.isRunning { return true }
        }
        EarsLog.note("whisper: didn't become ready"); stop()
        return false
    }

    func stop() {
        try? lifeline?.fileHandleForWriting.close()
        keeper = nil; lifeline = nil
    }

    func stopIfIdle(now: Date = Date()) { if running && starting == nil && now.timeIntervalSince(used) > Self.idleStop { stop() } }

    // The words, or nil if Whisper can't help: then Apple's text is used.
    func transcribe(_ wav: Data, prompt: String = names) async -> String? {
        if case .heard(let words) = await recognise(wav, prompt:prompt) { return words }
        return nil
    }

    func recognise(_ wav: Data, prompt: String) async -> Recognition {
        let began = Date()
        guard !Task.isCancelled, !SpeechQuality.stationary(wav), await ready(), !Task.isCancelled else { return .heard(nil) }
        do {
            var attempts = 0, why = ""
            let result = try await SpeechQuality.decode(duration: Double(wav.count - 44) / 32000, prompt:prompt, expected: spoken,
                                                        again: { why = ", again: " + $0 }, spoken: { [weak self] in self?.spoken = $0 }) { language,hints in
                attempts += 1
                return try await self.ask(wav,language:language,prompt:hints)
            }
            used = Date()
            EarsLog.note(String(format: "whisper: %d attempt(s) in %.2f s", attempts, Date().timeIntervalSince(began)) + why)
            return result
        } catch {
            if !Task.isCancelled { EarsLog.note("whisper: decoder unavailable"); stop() }
            return .heard(nil)
        }
    }

    // Only English and Ukrainian are allowed. Ukrainian is often taken for a close relative, and
    // asking for English then still gives that language's text, so a relative means Ukrainian.
    nonisolated static func language(of json: [String: Any]) -> (code: String, askAgain: Bool) {
        let detected = (json["detected_language"] as? String ?? "").lowercased()
        if ["english", "en"].contains(detected) { return ("en", false) }
        if ["ukrainian", "uk"].contains(detected) { return ("uk", false) }
        let odds = json["language_probabilities"] as? [String: Double] ?? [:]
        let relative = ["russian", "ru", "belarusian", "be"].contains(detected)
        return (relative || (odds["uk"] ?? 0) > (odds["en"] ?? 0) ? "uk" : "en", true)
    }

    // Phrases Whisper is known to produce from sound with no words in it. When Apple heard no words
    // either, one of these alone is not believed.
    nonisolated static func isPhantom(_ text: String) -> Bool {
        ["thank you", "thanks", "thank you very much", "thanks for watching", "thank you for watching", "you", "bye", "bye bye", "so", "okay",
         "дякую", "дякую за перегляд", "дякую за увагу", "до побачення"]
            .contains(text.lowercased().split { !$0.isLetter }.joined(separator: " "))
    }

    // On noise or silence Whisper tends to make words up, so what it doubts is speech is dropped.
    nonisolated static func words(in json: [String: Any]) -> String? {
        let segments = json["segments"] as? [[String: Any]] ?? []
        let kept = segments.filter { ($0["no_speech_prob"] as? Double ?? 0) < 0.6 }
        let text = (segments.isEmpty ? json["text"] as? String ?? "" : kept.compactMap { $0["text"] as? String }.joined())
            .replacingOccurrences(of: #"\[[^\]]*\]|\([^)]*\)|\*[^*]*\*"#, with: "", options: .regularExpression)   // "[BLANK_AUDIO]", "(music)"
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let bare = text.trimmingCharacters(in: .punctuationCharacters)
        return bare.isEmpty || text == names ? nil : text
    }

    // The Mac's own sound (MacSound), in any language, as timed parts: nil if Whisper can't help.
    func parts(_ wav: Data) async -> [(start: Double, end: Double, text: String)]? {
        let began = Date()
        guard await ready() else { return nil }
        do {
            let json = try await ask(wav, language: "auto", prompt: "")
            used = Date()
            let parts = Self.parts(in: json, duration:Double(wav.count - 44) / 32000)
            EarsLog.note(String(format: "whisper: mac sound in %.1f s, %d parts", Date().timeIntervalSince(began), parts.count))
            return parts
        } catch {
            if Task.isCancelled { return nil }
            EarsLog.note("whisper: " + error.localizedDescription); stop()
            return nil
        }
    }

    nonisolated static func parts(in json: [String: Any], duration: Double = .infinity) -> [(start: Double, end: Double, text: String)] {
        let parts = (json["segments"] as? [[String: Any]] ?? []).compactMap { s -> (start: Double, end: Double, text: String)? in
            guard (s["no_speech_prob"] as? Double ?? 0) < 0.6 else { return nil }
            let text = (s["text"] as? String ?? "")
                .replacingOccurrences(of: #"\[[^\]]*\]|\([^)]*\)|\*[^*]*\*"#, with: "", options: .regularExpression)
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            guard !text.trimmingCharacters(in: .punctuationCharacters).isEmpty else { return nil }
            let start = s["start"] as? Double ?? 0, end = s["end"] as? Double ?? 0
            guard start.isFinite, end.isFinite, start >= 0, end >= start, start < duration, !SpeechQuality.loop(text) else { return nil }
            return (start, min(end,duration), text)
        }
        return parts.count == 1 && isPhantom(parts[0].text) ? [] : parts
    }

    private func ask(_ wav: Data, language: String, prompt: String = names) async throws -> [String: Any] {
        let edge = "ca-\(UUID().uuidString)"
        var body = Data()
        func add(_ s: String) { body.append(Data(s.utf8)) }
        for (name, value) in ["response_format": "verbose_json", "language": language, "temperature": "0.0", "prompt": prompt] where !(name == "prompt" && value.isEmpty) {
            add("--\(edge)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        add("--\(edge)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"said.wav\"\r\nContent-Type: audio/wav\r\n\r\n")
        body.append(wav); add("\r\n--\(edge)--\r\n")
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/inference")!)
        // A long request takes longer to write down (the sound is 32,000 bytes a second).
        request.httpMethod = "POST"; request.timeoutInterval = max(Self.patience, 5 + Double(wav.count) / 32_000 * 0.5)
        request.setValue("multipart/form-data; boundary=\(edge)", forHTTPHeaderField: "Content-Type")
        let (data, _) = try await session.upload(for: request, from: body)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any], json["text"] != nil
        else { throw Failure("unexpected reply") }
        return json
    }
}
