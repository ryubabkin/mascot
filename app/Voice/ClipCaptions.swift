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
    static var unreadable: ArchiveError { ArchiveError(Language.pick("Its sound can't be read.", "Не вдалося прочитати звук.")) }
    static func samples(_ asset: AVAsset, start: Double, duration: Double) async throws -> Data {
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw ArchiveError(Language.pick("It has no sound.", "У ньому немає звуку.")) }
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 16000),
                                       duration: CMTime(seconds: duration, preferredTimescale: 16000))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false])
        guard reader.canAdd(output) else { throw unreadable }
        reader.add(output)
        guard reader.startReading() else { throw unreadable }
        defer { reader.cancelReading() }
        var pcm = [Int16]()
        while let sample = output.copyNextSampleBuffer(), let block = CMSampleBufferGetDataBuffer(sample) {
            try Task.checkCancellation()
            let size = CMBlockBufferGetDataLength(block)
            guard size > 0, size % 2 == 0, pcm.count + size / 2 <= 16 * 16000 else { throw unreadable }
            var part = [Int16](repeating: 0, count: size/2)
            let result = part.withUnsafeMutableBytes { bytes in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: size, destination: bytes.baseAddress!)
            }
            guard result == noErr else { throw unreadable }
            pcm += part
        }
        guard reader.status == .completed, !pcm.isEmpty else { throw unreadable }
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
    nonisolated static func reads(_ path: String) -> Bool { ["wav","m4a","mov","mp4","mp3","aiff","caf"].contains((path as NSString).pathExtension.lowercased()) }
    private static func ask() -> URL? {
        NSOpenPanel.file([.audio, .movie])
    }
    // The clip given (dropped on the mascot), or the one the user picks.
    func play(_ model: Model, file: URL? = nil) {
        guard !model.presenting, !model.sharedHolds, !model.inCallNow, !model.busy else { return }
        guard Whisper.enabled else { message = Language.pick("Needs Whisper on this Mac (see the install guide).", "Потрібен Whisper на цьому Mac (див. інструкцію зі встановлення)."); return }
        guard let url = file ?? Self.ask(), url.isFileURL, Self.reads(url.path) else { return }
        stop()
        let mine = run, mode = language
        let asset = AVURLAsset(url: url)
        running = true; message = Language.pick("Preparing captions…", "Готую субтитри…")
        work = Task { [weak model] in
            do {
                guard let model else { throw CancellationError() }
                var translation: TranslationSession?
                if mode != "original" {
                    let source = Locale.Language(identifier: mode == "uk" ? "en" : "uk")
                    let target = Locale.Language(identifier: mode)
                    guard await LanguageAvailability().status(from: source, to: target) == .installed else {
                        throw ArchiveError(Language.pick("macOS has no offline translation for this pair. Choose the original language.", "У macOS немає офлайн-перекладу для цієї пари. Виберіть мову оригіналу."))
                    }
                    translation = TranslationSession(installedSource: source, target: target)
                }
                let length = try await asset.load(.duration).seconds
                guard length.isFinite, length > 0 else { throw ArchiveError(Language.pick("It can't be played.", "Його не можна відтворити.")) }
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
                    guard let parts = await model.ears.writeDown(data) else { throw ArchiveError(Language.pick("Whisper didn't answer.", "Whisper не відповів.")) }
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
                    message = ""
                    player.play()
                    while player.currentTime().seconds < end - 0.045 {
                        try check()
                        guard item.status != .failed else { throw ArchiveError(Language.pick("Playback failed.", "Не вдалося відтворити.")) }
                        let shown = CaptionCue.visible(cues, at: player.currentTime().seconds)
                        if shown != line { line = shown }
                        try await Task.sleep(for: .milliseconds(90))
                    }
                    player.pause(); line = ""; start = end
                }
                if mine == run { stop(Language.pick("Finished.", "Готово.")) }
            } catch {
                if mine == run { stop((error as? ArchiveError)?.errorDescription ?? Language.pick("Stopped.", "Зупинено.")) }
            }
        }
    }
}

struct CaptionSettings: View {
    @ObservedObject var model: Model
    var file: URL? = nil      // a clip dropped on the mascot; otherwise the button asks for one
    @StateObject private var captions = ClipCaptions()
    var body: some View {
        Section {
            if captions.running {
                Button(Language.pick("Stop", "Зупинити")) { captions.stop() }
                VideoPlayer(player: captions.player).frame(height: 180).allowsHitTesting(false)
                Text(verbatim: captions.line).font(.headline)
            } else {
                Picker(Language.pick("Captions", "Субтитри"), selection: $captions.language) {
                    Text(Language.pick("Original language", "Мова оригіналу")).tag("original"); Text("English → Українська").tag("uk"); Text("Українська → English").tag("en")
                }
                Button(file.map { Language.pick("Play \($0.lastPathComponent)", "Відтворити \($0.lastPathComponent)") } ?? Language.pick("Choose a clip…", "Вибрати відео чи аудіо…")) { captions.play(model, file: file) }
                    .disabled(model.busy || model.presenting || model.sharedHolds || model.inCallNow)
            }
            if !captions.message.isEmpty { Text(verbatim: captions.message) }
        } footer: {
            Text(Language.pick("Up to five minutes, made on this Mac. Nothing is kept.", "До п’яти хвилин, на цьому Mac. Нічого не зберігається.")).font(.caption).foregroundStyle(.secondary)
        }
        .onDisappear { captions.stop() }
        .onChange(of: model.presenting) { _, value in if value { captions.stop() } }
        .onChange(of: model.busy) { _, value in if value { captions.stop() } }
    }
}
