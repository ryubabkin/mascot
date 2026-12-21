// Compares ways of understanding English and Ukrainian on the same recordings of your own voice.
//   sh tools/voice-compare/run.sh record          record each line of phrases.txt
//   sh tools/voice-compare/run.sh score           transcribe the recordings with every setup
// Everything runs on this Mac. Recordings stay in voice-test/ (ignored by git). Delete them when you're done.
import AVFoundation
import Speech
import CryptoKit

struct Failure: LocalizedError { let errorDescription: String?; init(_ m: String) { errorDescription = m } }

nonisolated(unsafe) var toolDir = URL(fileURLWithPath: "."), audioDir = URL(fileURLWithPath: ".")

func lines(_ name: String) throws -> [String] {
    let local = audioDir.appending(path: name)
    return try String(contentsOf: FileManager.default.fileExists(atPath: local.path) ? local : toolDir.appending(path: name), encoding: .utf8).split(separator: "\n").map(String.init)
        .filter { !$0.hasPrefix("#") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }
}
func audioFile(_ i: Int) -> URL { audioDir.appending(path: String(format: "%02d.wav", i + 1)) }

// MARK: record

func record() async throws {
    guard await AVCaptureDevice.requestAccess(for: .audio)
    else { throw Failure("No microphone access. Allow it for your terminal app in System Settings > Privacy & Security > Microphone.") }
    try FileManager.default.createDirectory(at: audioDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let phrases = try lines("phrases.txt")
    print("Lines you already recorded can be skipped with s.")
    print("Speak as you normally would. Type s to skip a line, q to quit.\n")
    for (i, phrase) in phrases.enumerated() {
        print("[\(i + 1)/\(phrases.count)]  \(phrase)")
        print("  Return = start, then Return = stop: ", terminator: ""); fflush(stdout)
        let key = readLine() ?? "q"
        if key == "q" { return }
        if key == "s" { continue }
        let recorder = try AVAudioRecorder(url: audioFile(i), settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16])
        guard recorder.record() else { throw Failure("Recording didn't start.") }
        print("  recording... ", terminator: ""); fflush(stdout)
        _ = readLine()
        recorder.stop()
        print("  saved\n")
    }
}

// MARK: score

func words(_ s: String) -> [String] {
    let digits = ["zero": "0", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10"]
    return s.lowercased().filter { !"'’ʼ".contains($0) }.split { !$0.isLetter && !$0.isNumber }.map { digits[String($0)] ?? String($0) }
}

func edits(_ a: [String], _ b: [String]) -> Int {
    var row = Array(0...b.count)
    for i in 0..<a.count {
        var previous = row[0]; row[0] = i + 1
        for j in 0..<b.count {
            let keep = row[j + 1]
            row[j + 1] = min(row[j + 1] + 1, row[j] + 1, previous + (a[i] == b[j] ? 0 : 1))
            previous = keep
        }
    }
    return row[b.count]
}

// The kind of line: English, Ukrainian, or Ukrainian with English names in it.
func kind(_ phrase: String) -> String {
    let cyrillic = phrase.range(of: "\\p{Cyrillic}", options: .regularExpression) != nil
    let latin = phrase.range(of: "[A-Za-z]", options: .regularExpression) != nil
    return !cyrillic ? "English" : latin ? "mixed" : "Ukrainian"
}

struct Heard { var text: String; var language: String; var confidence = 0.0; var retried = false }

let names = ["Claude", "Obsidian", "GitHub", "Ollama", "Gemma"]

// Apple's recogniser for one language, set up as the app uses it, plus how sure it is.
func apple(_ url: URL, _ language: String) async throws -> Heard {
    func run<M: SpeechModule>(_ module: M, _ collect: @escaping @Sendable () async throws -> (String, [Double])) async throws -> Heard {
        // A comparison must never install assets.
        let locales = language == "uk" ? await DictationTranscriber.installedLocales : await SpeechTranscriber.installedLocales
        guard locales.contains(where: { $0.identifier(.bcp47) == (language == "uk" ? "uk-UA" : "en-US") })
        else { throw Failure("Apple model unavailable locally") }
        let analyzer = SpeechAnalyzer(modules: [module])
        let context = AnalysisContext()
        context.contextualStrings[.general] = (language == "uk" ? ["Привіт Клод", "Клод"] : ["Hey Claude"]) + names
        try await analyzer.setContext(context)
        let result = Task { try await collect() }
        try await analyzer.start(inputAudioFile: AVAudioFile(forReading: url), finishAfterFile: true)
        let (text, sure) = try await result.value
        return Heard(text: text.trimmingCharacters(in: .whitespacesAndNewlines), language: language,
                     confidence: sure.isEmpty ? 0 : sure.reduce(0, +) / Double(sure.count))
    }
    @Sendable func sureness(_ text: AttributedString) -> [Double] { text.runs.compactMap { $0.transcriptionConfidence } }
    if language == "uk" {
        let p = DictationTranscriber.Preset.progressiveLongDictation
        let t = DictationTranscriber(locale: Locale(identifier: "uk-UA"), contentHints: p.contentHints, transcriptionOptions: p.transcriptionOptions,
                                     reportingOptions: p.reportingOptions, attributeOptions: p.attributeOptions.union([.transcriptionConfidence]))
        return try await run(t) {
            var final = "", tail = "", sure: [Double] = [], tailSure: [Double] = []
            for try await r in t.results {
                if r.isFinal { final += String(r.text.characters); sure += sureness(r.text); tail = ""; tailSure = [] }
                else { tail = String(r.text.characters); tailSure = sureness(r.text) }
            }
            return (final + tail, sure + tailSure)
        }
    }
    let p = SpeechTranscriber.Preset.progressiveTranscription
    let t = SpeechTranscriber(locale: Locale(identifier: "en-US"), transcriptionOptions: p.transcriptionOptions,
                              reportingOptions: p.reportingOptions, attributeOptions: p.attributeOptions.union([.transcriptionConfidence]))
    return try await run(t) {
        var final = "", tail = "", sure: [Double] = [], tailSure: [Double] = []
        for try await r in t.results {
            if r.isFinal { final += String(r.text.characters); sure += sureness(r.text); tail = ""; tailSure = [] }
            else { tail = String(r.text.characters); tailSure = sureness(r.text) }
        }
        return (final + tail, sure + tailSure)
    }
}

// Both at once on the same recording; the surer one wins.
func both(_ url: URL) async throws -> Heard {
    async let english = apple(url, "en")
    async let ukrainian = apple(url, "uk")
    let (e, u) = try await (english, ukrainian)
    if e.text.isEmpty { return u }
    if u.text.isEmpty { return e }
    return e.confidence >= u.confidence ? e : u
}

// whisper.cpp's own server, so the model is loaded once. It listens only to this Mac.
final class Whisper {
    static let server = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map { String($0) + "/whisper-server" }.first { FileManager.default.isExecutableFile(atPath: $0) } ?? ""
    static let model = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/Buddy/Models/whisper/ggml-large-v3-turbo-q5_0.bin").path
    static let port = Int.random(in: 50000...62000)
    private let process = Process()

    init() async throws {
        process.executableURL = URL(fileURLWithPath: Self.server)
        process.arguments = ["-m", Self.model, "--host", "127.0.0.1", "--port", String(Self.port), "-l", "auto"]
        process.standardOutput = FileHandle.nullDevice; process.standardError = FileHandle.nullDevice
        try process.run()
        let started = Date()
        while Date().timeIntervalSince(started) < 90 {
            try await Task.sleep(for: .milliseconds(300))
            guard process.isRunning else { break }
            if let (_, reply) = try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(Self.port)/")!),
               (reply as? HTTPURLResponse)?.statusCode == 200 {
                print(String(format: "Whisper loaded in %.1f s", Date().timeIntervalSince(started))); return
            }
        }
        stop(); throw Failure("whisper-server didn't start.")
    }

    func stop() { if process.isRunning { process.terminate() } }

    private func ask(_ url: URL, language: String, prompt: String) async throws -> [String: Any] {
        let edge = "ca-boundary-\(UUID().uuidString)"
        var body = Data()
        func add(_ s: String) { body.append(Data(s.utf8)) }
        var fields = ["response_format": "verbose_json", "language": language, "temperature": "0.0"]
        if !prompt.isEmpty { fields["prompt"] = prompt }
        for (name, value) in fields { add("--\(edge)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n") }
        add("--\(edge)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"line.wav\"\r\nContent-Type: audio/wav\r\n\r\n")
        body.append(try Data(contentsOf: url)); add("\r\n--\(edge)--\r\n")
        var request = URLRequest(url: URL(string: "http://127.0.0.1:\(Self.port)/inference")!)
        request.httpMethod = "POST"; request.timeoutInterval = 60
        request.setValue("multipart/form-data; boundary=\(edge)", forHTTPHeaderField: "Content-Type")
        let (data, _) = try await URLSession.shared.upload(for: request, from: body)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any], json["text"] != nil
        else { throw Failure("Unexpected reply: " + String(decoding: data.prefix(200), as: UTF8.self)) }
        return json
    }

    // Only English and Ukrainian are allowed: if it picks anything else, it is asked again with
    // one of the two.
    func transcribe(_ url: URL, prompt: String) async throws -> Heard {
        var json = try await ask(url, language: "auto", prompt: prompt)
        let odds = json["language_probabilities"] as? [String: Double] ?? [:]
        let en = odds["en"] ?? 0, uk = odds["uk"] ?? 0
        let detected = (json["detected_language"] as? String ?? json["language"] as? String ?? "").lowercased()
        // Ukrainian is often taken for a close relative, and asking for English then still gives that
        // language's text. With only two languages allowed, a relative means Ukrainian.
        let relative = ["russian", "ru", "belarusian", "be"].contains(detected)
        let wanted = ["english","en"].contains(detected) ? "en" : ["ukrainian","uk"].contains(detected) || relative || uk > en ? "uk" : "en"
        let isWanted = detected == wanted || detected == (wanted == "uk" ? "ukrainian" : "english")
        if odds.isEmpty { throw Failure("The reply has no language probabilities.") }
        if !isWanted { json = try await ask(url, language: wanted, prompt: prompt) }
        return Heard(text: (json["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines), language: wanted, retried: !isWanted)
    }
}

func score() async throws {
    // Only the lines that have a recording are scored.
    let phrases = try lines("phrases.txt").enumerated().filter { FileManager.default.fileExists(atPath: audioFile($0.offset).path) }
    guard !phrases.isEmpty else { throw Failure("No recordings in \(audioDir.path). Run the record step first.") }
    typealias Setup = (name: String, choosesLanguage: Bool, run: (URL) async throws -> Heard)
    var setups: [Setup] = [
        ("Apple, English only", false, { try await apple($0, "en") }),
        ("Apple, Ukrainian only", false, { try await apple($0, "uk") }),
        ("A: Apple, both at once", true, { try await both($0) }),
    ]
    var whisper: Whisper?
    if FileManager.default.fileExists(atPath: Whisper.server) && FileManager.default.fileExists(atPath: Whisper.model) {
        let w = try await Whisper()
        whisper = w

        setups.append(("B: Whisper", true, { try await w.transcribe($0, prompt: "") }))
        setups.append(("B: Whisper, told the names", true, { try await w.transcribe($0, prompt: "Claude, Клод, " + names.dropFirst().joined(separator: ", ") + ".") }))
    } else { print("Whisper isn't installed: comparing Apple's recognisers only.") }
    defer { whisper?.stop() }

    var table: [String] = []
    for setup in setups {
        var first = true
        print("\n== \(setup.name)")
        var wrong: [String: Int] = [:], total: [String: Int] = [:]
        var rightLanguage = 0, woke = 0, shouldWake = 0, falseWakes = 0, quiet = 0, times: [Double] = []
        do {
            for (i, phrase) in phrases {
                let started = Date()
                let heard = try await setup.run(audioFile(i))
                times.append(Date().timeIntervalSince(started))
                let reference = ["<silence>", "<noise>"].contains(phrase) ? "" : phrase
                let digest = SHA256.hash(data: try Data(contentsOf: audioFile(i))).map { String(format: "%02x", $0) }.joined()
                let row: [String:Any] = ["digest": digest, "retried": heard.retried, "engine": setup.name, "id": i+1, "ms": Int(times.last! * 1000),
                    "first": first, "heard": heard.text, "expected": reference, "language": reference.isEmpty ? "quiet" : kind(reference)]
                let data = try JSONSerialization.data(withJSONObject: row)
                print("RESULT " + String(decoding: data, as: UTF8.self))
                first = false
                let expected = words(reference), errors = edits(expected, words(heard.text)), group = reference.isEmpty ? "quiet" : kind(reference)
                wrong[group, default: 0] += min(errors, expected.count); total[group, default: 0] += expected.count
                let languageRight = heard.language == (group == "English" ? "en" : "uk")
                if !reference.isEmpty && languageRight { rightLanguage += 1 }
                let isRequest = WakePhrase.command(in: phrase) != nil, didWake = WakePhrase.command(in: heard.text) != nil
                if isRequest { shouldWake += 1; if didWake { woke += 1 } } else { quiet += 1; if didWake { falseWakes += 1 } }
                print(String(format: "%02d %@ ", i + 1, errors == 0 ? "   " : "x\(errors)") + (setup.choosesLanguage ? "[\(heard.language)\(languageRight ? "" : " WRONG")] " : "") + heard.text)
            }
        } catch { print("failed:", error.localizedDescription); table.append("\(setup.name): failed"); continue }
        let rates = ["English", "Ukrainian", "mixed"].map { group in
            total[group].map { String(format: "%@ %.0f%%", group, 100 * Double(wrong[group] ?? 0) / Double($0)) } ?? "\(group) -"
        }.joined(separator: ", ")
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        print("Harness peak bytes", usage.ru_maxrss)
        let sorted = times.sorted()
        table.append("\(setup.name)\n    word errors: \(rates)\n    "
            + (setup.choosesLanguage ? "right language \(rightLanguage)/\(phrases.filter { !$0.element.hasPrefix("<") }.count), " : "")
            + "woke \(woke)/\(shouldWake), false wakes \(falseWakes)/\(quiet), "
            + String(format: "typical %.2f s, slowest %.2f s per line", sorted[sorted.count / 2], sorted.last!))
    }
    print("\n=== summary (\(phrases.count) recordings; lower word errors are better)")
    table.forEach { print($0) }
}

@main struct Compare {
    static func main() async {
        let args = CommandLine.arguments
        guard args.count >= 4 else { print("usage: voice-compare record|score <tool dir> <audio dir>"); exit(64) }
        toolDir = URL(fileURLWithPath: args[2]); audioDir = URL(fileURLWithPath: args[3])
        do {
            if args[1] == "record" { try await record() } else { try await score() }
        } catch { print("error:", error.localizedDescription); exit(1) }
    }
}
