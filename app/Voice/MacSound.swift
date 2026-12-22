// What the Mac itself plays. While "Hear what the Mac plays" is on,
// the last 30 seconds of the Mac's own sound are kept in memory, only while something is playing: never on disk,
// and heard by nothing until the user asks ("what did he just say?"). Then Whisper, on this Mac, writes it down,
// and only the words go to the conversation. The one exception: Apple's sound
// classifier, on this Mac, listens to the last five seconds every few seconds while something plays, and only the
// names of the kinds it hears, with their confidence, go to the look (SoundKind). Its own voice and the apps never pictured (PrivateApps) are left out;
// the microphone is not part of it. Songs are named by their words only: matching music needs Apple's Shazam
// service, which an app without an Apple developer team can't use.
//
// The sound comes from a Core Audio process tap (macOS 14.2), not ScreenCaptureKit: a ScreenCaptureKit stream,
// even for sound only, counts as "the screen is watched" (measured),
// which hides the mascot as when the screen is shared. The tap needs "System Audio Recording Only" access, which
// macOS asks for the first time it starts; without it the tap hears silence.
import AVFoundation
import CoreAudio
import os

// The kept sound, 16 kHz mono: pieces with the time each ended, none older than 30 seconds.
final class SoundRing: Sendable {
    static let rate = 16_000, kept = 30.0
    static let silence: Float = 0.003            // quieter than this all through, nothing was playing
    private let pieces = OSAllocatedUnfairLock(initialState: [(at: Date, samples: [Int16])]())

    func add(_ samples: [Int16], at now: Date = Date()) {
        guard !samples.isEmpty else { return }
        pieces.withLock { p in p.append((now, samples)); p.removeAll { now.timeIntervalSince($0.at) > Self.kept } }
    }

    // Sound older than 30 seconds goes even while nothing new comes.
    func prune(now: Date = Date()) { pieces.withLock { p in p.removeAll { now.timeIntervalSince($0.at) > Self.kept } } }

    // The last 30 seconds up to now as a WAV file, each piece at its own time and silence between, so that a
    // part's place in it says how long ago it was; and how many seconds it spans. nil when only silence is kept.
    func take(now: Date = Date()) -> (wav: Data, seconds: Double)? {
        let kept = pieces.withLock { p in p.filter { now.timeIntervalSince($0.at) <= Self.kept } }
        let loud = Int16(Self.silence * 32767)
        guard kept.contains(where: { $0.samples.contains { abs(Int($0)) > Int(loud) } }) else { return nil }
        let rate = Double(Self.rate)
        let start = max(now.addingTimeInterval(-Self.kept), kept.map { $0.at.addingTimeInterval(-Double($0.samples.count) / rate) }.min() ?? now)
        var line = [Int16](repeating: 0, count: max(1, Int(now.timeIntervalSince(start) * rate)))
        for piece in kept {
            let end = Int(piece.at.timeIntervalSince(start) * rate)
            for (i, s) in piece.samples.enumerated() { let at = end - piece.samples.count + i; if at >= 0 && at < line.count { line[at] = s } }
        }
        return (AudioMemory.wav(line), Double(line.count) / rate)
    }

    // The last few seconds as they came (none before `after`), the newest last, for the sound's kind (SoundKind); nil
    // when they are silence.
    func latest(_ seconds: Double, after: Date = .distantPast, now: Date = Date()) -> [Int16]? {
        let kept = pieces.withLock { p in p.filter { now.timeIntervalSince($0.at) <= seconds && $0.at >= after } }
        let loud = Int(Self.silence * 32767), all = kept.flatMap(\.samples)
        guard all.contains(where: { abs(Int($0)) > loud }) else { return nil }
        return Array(all.suffix(Int(seconds * Double(Self.rate))))
    }

    func clear() { pieces.withLock { $0.removeAll() } }
}

// What a listen found, for the request under way.
enum HeardSound {
    case sound(wav: Data, seconds: Double)
    case off, noAccess, silent
}

// Turns the tap's sound (any rate, any number of channels) into 16 kHz mono, a box filter over each output sample.
// Only the tap's own queue calls it.
final class SoundShrinker: @unchecked Sendable {
    private let step: Double
    private var sum: Float = 0, count = 0, position = 0.0
    init(rate: Double) { step = max(1, rate / Double(SoundRing.rate)) }
    func shrink(_ mono: (Int) -> Float, frames: Int) -> [Int16] {
        var out: [Int16] = []; out.reserveCapacity(Int(Double(frames) / step) + 1)
        for i in 0..<frames {
            sum += mono(i); count += 1; position += 1
            if position >= step {
                out.append(Int16(max(-1, min(1, sum / Float(count))) * 32767))
                sum = 0; count = 0; position -= step
            }
        }
        return out
    }
}

@MainActor final class MacSound {
    static let pollEvery = 2.0, quietBeforeStop = 10.0, retryAfter = 60.0
    let ring = SoundRing()
    private(set) var on = false
    private var tap = AudioObjectID(0), device = AudioObjectID(0), proc: AudioDeviceIOProcID?
    private var poll: Timer?, playedAt = Date.distantPast, failedAt = Date.distantPast
    private var leftOut: Set<AudioObjectID> = []      // the process objects the tap leaves out
    private var output = ""                           // the output device it was made with

    var capturing: Bool { proc != nil }

    func set(on: Bool) {
        guard on != self.on else { return }
        self.on = on
        if on {
            poll = Timer.scheduledTimer(withTimeInterval: Self.pollEvery, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
            check()
        } else {
            poll?.invalidate(); poll = nil
            stopTap(); ring.clear()          // stopped first: Core Audio's stop returns once no more sound comes
        }
    }

    func take() -> HeardSound {
        guard on else { return .off }
        if let s = ring.take() { return .sound(wav: s.wav, seconds: s.seconds) }
        // Something played while it was capturing, yet only silence came: the access is missing.
        return capturing && Date().timeIntervalSince(playedAt) < SoundRing.kept ? .noAccess : .silent
    }

    // Every two seconds: who is playing, and what to leave out. Captured only while another app plays sound.
    private func check() {
        guard on else { return }
        ring.prune()
        let processes = Self.processes()
        let own = ProcessInfo.processInfo.processIdentifier
        let list = PrivateApps.list
        let left = Set(processes.filter { $0.pid == own || Self.isOwnVoice($0.bundle) || PrivateApps.covers($0.bundle, in: list) }.map(\.id))
        if processes.contains(where: { $0.playing && !left.contains($0.id) }) { playedAt = Date() }
        let wanted = Date().timeIntervalSince(playedAt) < Self.quietBeforeStop
        if capturing, let now = Self.outputUID(), now != output { stopTap() }      // another output (headphones unplugged): the tap hung on the old one
        if capturing && left != leftOut {
            // An app never pictured began, or the list changed: what was kept may hold it, so it goes too.
            if !left.subtracting(leftOut).isEmpty { ring.clear() }
            stopTap()
        }
        if wanted && !capturing && Date().timeIntervalSince(failedAt) > Self.retryAfter { startTap(leaving: left) }
        if !wanted && capturing { stopTap() }          // what was kept stays until it is 30 seconds old
    }

    private func startTap(leaving left: Set<AudioObjectID>) {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: Array(left))
        description.uuid = UUID(); description.isPrivate = true; description.muteBehavior = .unmuted
        var tap = AudioObjectID(0)
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return failed("tap") }
        var format = AudioStreamBasicDescription()
        guard Self.get(tap, kAudioTapPropertyFormat, &format) == noErr, format.mSampleRate > 0, let avFormat = AVAudioFormat(streamDescription: &format),
              avFormat.commonFormat == .pcmFormatFloat32 else { AudioHardwareDestroyProcessTap(tap); return failed("format") }
        guard let outputUID = Self.outputUID() else { AudioHardwareDestroyProcessTap(tap); return failed("output") }
        let settings: [String: Any] = [kAudioAggregateDeviceNameKey: "Buddy hearing", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID, kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true, kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: description.uuid.uuidString]]]
        var device = AudioObjectID(0)
        guard AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device) == noErr else { AudioHardwareDestroyProcessTap(tap); return failed("device") }
        let ring = ring, shrinker = SoundShrinker(rate: format.mSampleRate), channels = Int(format.mChannelsPerFrame)
        var proc: AudioDeviceIOProcID?
        let made = AudioDeviceCreateIOProcIDWithBlock(&proc, device, DispatchQueue(label: "mac-sound")) { _, input, _, _, _ in
            guard let buffer = AVAudioPCMBuffer(pcmFormat: avFormat, bufferListNoCopy: input, deallocator: nil), let data = buffer.floatChannelData else { return }
            let stride = buffer.stride, interleaved = avFormat.isInterleaved
            let mono: (Int) -> Float = { i in
                var sum: Float = 0
                for c in 0..<channels { sum += interleaved ? data[0][i * stride + c] : data[c][i] }
                return sum / Float(max(1, channels))
            }
            ring.add(shrinker.shrink(mono, frames: Int(buffer.frameLength)))
        }
        guard made == noErr, let proc, AudioDeviceStart(device, proc) == noErr else {
            if let proc { AudioDeviceDestroyIOProcID(device, proc) }
            AudioHardwareDestroyAggregateDevice(device); AudioHardwareDestroyProcessTap(tap); return failed("start")
        }
        self.tap = tap; self.device = device; self.proc = proc; leftOut = left; output = outputUID
    }
    private static func outputUID() -> String? {
        var output = AudioObjectID(0), uid: CFString = "" as CFString
        guard get(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, &output) == noErr,
              get(output, kAudioDevicePropertyDeviceUID, &uid) == noErr else { return nil }
        return uid as String
    }

    private func failed(_ step: String) { failedAt = Date(); EarsLog.note("mac sound: couldn't start (\(step))") }

    private func stopTap() {
        guard let proc else { return }
        AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc)
        AudioHardwareDestroyAggregateDevice(device); AudioHardwareDestroyProcessTap(tap)
        self.proc = nil; tap = 0; device = 0; leftOut = []
    }

    // The Mac's voices speak for the assistant in a process of their own.
    nonisolated static func isOwnVoice(_ bundle: String?) -> Bool { bundle?.hasPrefix("com.apple.speech.") == true }

    // The processes Core Audio knows, with their bundle id and whether each is playing or recording now.
    nonisolated static func processes() -> [(id: AudioObjectID, pid: pid_t, bundle: String?, playing: Bool, recording: Bool)] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.map { id in
            var pid: pid_t = 0, running: UInt32 = 0, recording: UInt32 = 0, bundle: CFString = "" as CFString
            _ = get(id, kAudioProcessPropertyPID, &pid)
            _ = get(id, kAudioProcessPropertyIsRunningOutput, &running)
            _ = get(id, kAudioProcessPropertyIsRunningInput, &recording)
            let named = get(id, kAudioProcessPropertyBundleID, &bundle) == noErr && CFStringGetLength(bundle) > 0
            return (id, pid, named ? bundle as String : nil, running != 0, recording != 0)
        }
    }

    private nonisolated static func get<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ value: inout T) -> OSStatus {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value)
    }

    // Whisper's parts as lines, each with how long ago it ended, the newest last.
    nonisolated static func lines(_ parts: [(start: Double, end: Double, text: String)], seconds: Double) -> String {
        parts.map { p in
            let ago = max(0, Int((seconds - p.end).rounded()))
            return "- \(ago == 0 ? "just now" : "\(ago) s ago"): \(p.text.trimmingCharacters(in: .whitespaces))"
        }.joined(separator: "\n")
    }
}
