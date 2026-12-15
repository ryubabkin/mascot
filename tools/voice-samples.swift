// Renders one test line per voice and style to WAV files. Usage: swift voice-samples.swift <out dir>
// Includes every installed English female voice, so rerun it after downloading better ones.
import AVFoundation

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let line = "Hi, I'm Claude. You've got three tasks today, and the first one starts in ten minutes. Want me to pull it up?"
let styles: [(String, Float, Float)] = [("natural", 1.0, 1.0), ("bright", 1.18, 1.06)]  // name, pitch, rate factor

let voices = AVSpeechSynthesisVoice.speechVoices().filter {
    $0.language.hasPrefix("en") && $0.gender == .female
        && !$0.identifier.contains("eloquence") && !$0.identifier.contains("speech.synthesis.voice")
}
let synth = AVSpeechSynthesizer()
for voice in voices.sorted(by: { $0.name < $1.name }) {
    for (style, pitch, rate) in styles {
        let u = AVSpeechUtterance(string: line)
        u.voice = voice
        u.pitchMultiplier = pitch
        u.rate = AVSpeechUtteranceDefaultSpeechRate * rate
        let quality = ["", "compact", "enhanced", "premium"][min(voice.quality.rawValue, 3)]
        let url = out.appending(path: "\(voice.name)-\(voice.language)-\(quality)-\(style).wav")
        try? FileManager.default.removeItem(at: url)
        var file: AVAudioFile?, finished = false
        synth.write(u) { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { return }
            if pcm.frameLength == 0 { finished = true; return }
            if file == nil {
                file = try? AVAudioFile(forWriting: url, settings: pcm.format.settings,
                                        commonFormat: pcm.format.commonFormat, interleaved: pcm.format.isInterleaved)
            }
            try? file?.write(from: pcm)
        }
        let deadline = Date().addingTimeInterval(30)
        while !finished && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
        print(finished ? "ok  " : "TIMEOUT", url.lastPathComponent, file.map { String(format: "%.1f s", Double($0.length) / $0.fileFormat.sampleRate) } ?? "no audio")
    }
}
