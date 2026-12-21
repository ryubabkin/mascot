import AVFoundation
import Translation
import SwiftUI
import UniformTypeIdentifiers
import AVKit

struct CaptionCue: Equatable {
    let start: Double, end: Double, text: String
    static func visible(_ cues: [Self], at seconds: Double) -> String {
        cues.first { $0.start <= seconds && seconds < $0.end }?.text ?? ""
    }
}

enum ClipAudio {
    static func samples(_ asset: AVAsset, start: Double, duration: Double) async throws -> Data {
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw ArchiveError("No audio track.") }
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 16000),
                                       duration: CMTime(seconds: duration, preferredTimescale: 16000))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false])
        guard reader.canAdd(output) else { throw ArchiveError("Unsupported audio format.") }
        reader.add(output)
        guard reader.startReading() else { throw ArchiveError("Could not read the audio.") }
        defer { reader.cancelReading() }
        var pcm = [Int16]()
        while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
            try Task.checkCancellation()
            let size = CMBlockBufferGetDataLength(block)
            guard size > 0, size % 2 == 0, pcm.count + size / 2 <= 16 * 16000 else { throw ArchiveError("Invalid audio window.") }
            var part = [Int16](repeating: 0, count: size/2)
            let result = part.withUnsafeMutableBytes { bytes in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: size, destination: bytes.baseAddress!)
            }
            guard result == noErr else { throw ArchiveError("Incomplete audio.") }
            pcm += part
        }
        guard reader.status == .completed, !pcm.isEmpty else { throw ArchiveError("Audio unavailable.") }
        return AudioMemory.wav(pcm)
    }
}

@MainActor final class ClipCaptions: ObservableObject {
    @Published var language = "original"
    @Published var message = ""
    @Published var running = false
    @Published var line = ""
    let player = AVPlayer()
    private var work: Task<Void, Never>?
    private var run = UUID()
    func stop(_ message: String = "") {
        run = UUID()
        work?.cancel(); work = nil
        player.pause(); player.replaceCurrentItem(with: nil)
        line = ""; running = false; self.message = message
    }
    func choose(_ model: Model) {
        guard !model.presenting, !model.sharedHolds, !model.inCallNow, !model.busy else { return }
        guard Whisper.enabled else { message = "Enable installed local recognition or use selected text."; return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .movie]
        guard panel.runModal() == .OK, let url = panel.url, url.isFileURL,
              ["wav","m4a","mov","mp4","mp3","aiff","caf"].contains(url.pathExtension.lowercased()) else { return }
        stop()
        let mine = run, mode = language
        let asset = AVURLAsset(url: url)
        running = true; message = "Preparing local captions…"
        work = Task { [weak model] in
            do {
                guard let model else { throw CancellationError() }
                var translation: TranslationSession?
                if mode != "original" {
                    let source = Locale.Language(identifier: mode == "uk" ? "en" : "uk")
                    let target = Locale.Language(identifier: mode)
                    guard await LanguageAvailability().status(from: source, to: target) == .installed else {
                        throw ArchiveError("Translation pair unavailable locally. Choose original captions or selected text.")
                    }
                    translation = TranslationSession(installedSource: source, target: target)
                }
                let length = try await asset.load(.duration).seconds
                guard length.isFinite, length > 0 else { throw ArchiveError("No playable clip.") }
                let limit = min(300, length), deadline = Date() + 420
                @MainActor func check() throws {
                    guard mine == run, !Task.isCancelled, !model.presenting, !model.sharedHolds,
                          !model.inCallNow, !model.desktopUnavailable, !model.busy, !model.listening,
                          FileManager.default.isReadableFile(atPath: url.path), Date() < deadline else { throw CancellationError() }
                }
                try check()
                let item = AVPlayerItem(asset: asset)
                player.replaceCurrentItem(with: item)
                var start = 0.0
                while start < limit - 0.025 {
                    try check()
                    let end = min(limit, start + 12)
                    let data = try await ClipAudio.samples(asset, start: start, duration: end-start)
                    try check()
                    guard let parts = await model.ears.writeDown(data) else { throw ArchiveError("Local recognition unavailable.") }
                    var cues = [CaptionCue]()
                    for segment in parts {
                        try check()
                        let text = try await translation?.translate(segment.text).targetText ?? segment.text
                        cues.append(.init(start: start + segment.start, end: start + segment.end, text: text))
                    }
                    try check()
                    item.forwardPlaybackEndTime = CMTime(seconds: end, preferredTimescale: 16000)
                    await player.seek(to: CMTime(seconds: start, preferredTimescale: 16000), toleranceBefore: .zero, toleranceAfter: .zero)
                    try check()
                    message = "Local captions · up to five minutes"
                    player.play()
                    while player.currentTime().seconds < end - 0.045 {
                        try check()
                        guard item.status != .failed else { throw ArchiveError("Playback failed.") }
                        let shown = CaptionCue.visible(cues, at: player.currentTime().seconds)
                        if shown != line { line = shown }
                        try await Task.sleep(for: .milliseconds(90))
                    }
                    player.pause(); line = ""; start = end
                }
                if mine == run { stop("Finished.") }
            } catch {
                if mine == run { stop((error as? ArchiveError)?.errorDescription ?? "Captioning stopped.") }
            }
        }
    }
}

struct CaptionSettings: View {
    @ObservedObject var model: Model
    @StateObject private var captions = ClipCaptions()
    var body: some View {
        VStack(alignment: .leading) {
            if captions.running {
                Button("Stop captions") { captions.stop() }
                VideoPlayer(player: captions.player).frame(height: 180).allowsHitTesting(false)
                Text(verbatim: captions.line).font(.headline)
            } else {
                Picker("Language", selection: $captions.language) {
                    Text("Original").tag("original"); Text("English → Українська").tag("uk"); Text("Українська → English").tag("en")
                }
                Button("Choose and play a local clip…") { captions.choose(model) }
                    .disabled(model.busy || model.presenting || model.sharedHolds || model.inCallNow)
            }
            Text(captions.message)
            Text("Up to five minutes. Each 12-second section is processed on this Mac before playback. No microphone, system audio or transcript archive.")
        }
        .onDisappear { captions.stop() }
        .onChange(of: model.presenting) { _, value in if value { captions.stop() } }
        .onChange(of: model.busy) { _, value in if value { captions.stop() } }
    }
}
