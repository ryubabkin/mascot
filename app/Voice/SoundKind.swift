// What kind of sound the Mac is playing: Apple's own sound classifier (SoundAnalysis,
// on this Mac, with no network) listens to the last few seconds that MacSound keeps in memory while "Hear what the Mac
// plays" is on, and says what it hears, each with a confidence: music, singing, speech, laughter, an instrument, and
// about 300 more. The look is told the strongest few as facts; what they mean is its own to judge. The samples are read
// from memory and dropped: nothing is kept or sent. The apps never pictured are not in the kept sound to begin with.
import AVFoundation
import SoundAnalysis

enum SoundKind {
    struct Label: Equatable, Sendable { let name: String; let confidence: Double }
    static let listens = 5.0            // seconds of the kept sound it listens to
    // Made once: setting Apple's model up again for every listen, through hours of music, would cost for nothing.
    // Used by one listen at a time (SoundListener).
    nonisolated(unsafe) private static let request = try? SNClassifySoundRequest(classifierIdentifier: .version1)

    // Apple's labels, averaged over the windows the classifier looks at, strongest first. Empty when it can't run.
    nonisolated static func classify(_ samples: [Int16], rate: Double) -> [Label] {
        guard samples.count >= Int(rate), let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)), let out = buffer.floatChannelData?[0],
              let request else { return [] }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (i, s) in samples.enumerated() { out[i] = Float(s) / 32767 }
        let analyzer = SNAudioStreamAnalyzer(format: format), heard = Heard()
        guard (try? analyzer.add(request, withObserver: heard)) != nil else { return [] }
        analyzer.analyze(buffer, atAudioFramePosition: 0)
        analyzer.completeAnalysis()          // the results have come by the time it returns
        return heard.average
    }
    private final class Heard: NSObject, SNResultsObserving {
        var sums: [String: Double] = [:], windows = 0
        func request(_ request: SNRequest, didProduce result: SNResult) {
            guard let r = result as? SNClassificationResult else { return }
            windows += 1
            for c in r.classifications { sums[c.identifier, default: 0] += c.confidence }
        }
        var average: [Label] { windows == 0 ? [] : sums.map { Label(name: $0.key, confidence: $0.value / Double(windows)) }.sorted { $0.confidence > $1.confidence } }
    }

    // The strongest three, as told: "music 0.93, singing 0.71, guitar 0.40".
    static func words(_ labels: [Label]) -> String {
        labels.prefix(3).map { "\($0.name.replacingOccurrences(of: "_", with: " ")) \(String(format: "%.2f", $0.confidence))" }.joined(separator: ", ")
    }
}

// Listens in the background, one listen at a time, and gives what the last one heard: the sense never waits for it.
// When it is not playing (sound stopped, a call) what it heard is forgotten, a listen still under way is dropped,
// and the next listens hear only sound that came after listening began again, not what played before.
@MainActor final class SoundListener {
    private var heard: [SoundKind.Label] = [], round = 0, since: Date?
    private(set) var pending: Task<Void, Never>?        // the listen under way
    func listen(_ ring: SoundRing, playing: Bool, now: Date = Date()) -> [SoundKind.Label] {
        guard playing else { heard = []; round += 1; since = nil; return [] }
        let from = since ?? now; since = from
        if pending == nil {
            let mine = round
            pending = Task.detached {
                let samples = ring.latest(SoundKind.listens, after: from)
                let labels = samples.map { SoundKind.classify($0, rate: Double(SoundRing.rate)) } ?? []
                await MainActor.run {
                    self.pending = nil
                    if self.round == mine { self.heard = labels }
                }
            }
        }
        return heard
    }
}
