// The ears: the microphone and what comes out of it. It opens and closes the microphone as the
// conversation wishes, brings a dead one back, notices the wake phrase, decides when what is being
// said is complete, and has Whisper write it down. It knows nothing of requests, answers or windows:
// the conversation (its owner) decides when it should listen and what to do with what it heard.
// Voice only ever submits a request; approving takes a click.
import AVFoundation

@MainActor protocol EarsOwner: AnyObject {
    // The conversation's side, asked as needed.
    var inConversation: Bool { get }        // whatever is heard is a request: no wake phrase needed
    var micWanted: Bool { get }             // should the microphone be open now?
    var isAnswering: Bool { get }           // working or talking: what is heard then is not for it
    var wantsWakeEar: Bool { get }          // it may wait for the wake phrase: "always listen" is on
    var saving: Bool { get }
    var holding: Bool { get }               // Fn is held: the request ends when it is let go, not at a pause

    // What the ears report.
    func earsWoke(now: Date)                // the wake phrase, while asleep
    func earsWereAddressed()                // the wake phrase, at any time
    func earsShow(_ words: String)          // the words so far
    func earsCapturing(_ on: Bool)          // something is being said
    func earsTranscribing(_ on: Bool)       // Whisper is writing it down
    func earsHeard(_ words: String, now: Date, voiceEnd: TimeInterval?)   // a complete utterance, perhaps empty
    func earsUncertain(_ draft: String, now: Date)
    func earsOpened()                       // the microphone has just opened
    func earsNeedSpeechModel()
    func earsTook(whisper milliseconds: Int)
    func earsDropped(_ why: String)         // what was said was written down but not used (for the debug log)
    // The microphone can't be used. `repeated`: it kept dying; otherwise it never opened.
    func earsFailed(_ message: String, repeated: Bool)
}

@MainActor final class Ears {
    weak var owner: EarsOwner?

    static let patience = 20.0          // opening the microphone never takes this long unless it hangs
    static let voiceNeeded = 0.5, quietAfterVoice = 1.0, quietWithoutText = 2.2
    static let longestRequest = 55.0    // a minute of sound is kept
    static let textPause = 1.2, longPause = 4.0, nothingSaid = 8.0, freshAfter = 300.0

    // Whisper writes down what was said, in either language. Apple's text stands in if it can't.
    var personalHints: () -> String = { Whisper.names }
    private let whisper = Whisper()
    var earlyEnabled: () -> Bool = { UserDefaults.standard.bool(forKey: "earlyWhisper") }
    private struct Early {
        let sound: Data
        let changed: Date
        let task: Task<Recognition, Never>
    }
    private var early: Early?
    var secondOpinion: () -> Bool = { false }                   // on once the app is up and Whisper is there
    var checkedDecode: ((Data) async -> Recognition)?
    private func decode(_ data: Data) async -> Recognition {
        if let checkedDecode { return await checkedDecode(data) }
        return .heard(await understand(data))
    }
    var understand: (Data) async -> String? = { _ in nil }
    var takeAudio: (Int) -> Data? = { _ in nil }                // the sound since a mark
    var voiceSince: (Int) -> (heard: Double, quiet: Double)? = { _ in nil }
    var audioMark: (Double) -> Int = { _ in 0 }                 // a mark this many seconds back

    // The microphone.
    private var listener = Listener()
    private let retry = RouteRecovery()
    private(set) var allowed = false    // set once the app is up; tests never open the microphone
    private(set) var isOpen = false
    #if SELFTEST
    // Simulate the listener opening without replacing speech delivery with testDeliver.
    func openForTest() { precondition(!allowed); isOpen = true }
    #endif
    private var reopenWanted = false, working = false, workingSince = Date.distantPast, turn = 0
    private var openedAt = Date.distantPast, session = 0, revivals = 0, failures = 0

    // The utterance under way.
    private(set) var capturing = false
    private var command = "", startedAt = Date.distantPast, changedAt = Date.distantPast
    private(set) var transcribing = false
    private(set) var blind = false      // Whisper is asked about a voice Apple had no words for
    private var hearing = 0, captureMark = 0, listenMark = 0, openedByWake = false

    // Open, and delivering sound.
    var healthy: Bool { isOpen && listener.fault == nil }

    // Once the app is up: the real microphone and the real Whisper.
    func goLive() {
        allowed = true
        secondOpinion = { Whisper.enabled }
        checkedDecode = { [unowned self] in await whisper.recognise($0, prompt:personalHints()) }
        takeAudio = { [unowned self] in listener.memory.wav(from: $0) }
        voiceSince = { [unowned self] in isOpen ? listener.memory.voice(since: $0) : nil }
        audioMark = { [unowned self] in listener.memory.mark(back: $0) }
    }

    // Loads Whisper ahead, when a request is on its way.
    func prepare() { if secondOpinion() && allowed { Task { await whisper.ready() } } }

    func shutDown() { early?.task.cancel(); early = nil; whisper.stop() }

    var whisperLoaded: Bool { whisper.running }
    // The Mac's own sound written down (MacSound): the same Whisper, any language.
    func writeDown(_ wav: Data) async -> [(start: Double, end: Double, text: String)]? { Whisper.installed ? await whisper.parts(wav) : nil }

    func forgiveFailures() { failures = 0 }

    // MARK: Opening and closing

    // One worker brings the microphone in line with what is wanted, so changes never race.
    func refresh() {
        guard allowed, !working else { return }
        retry.cancel()
        working = true; workingSince = Date(); turn += 1
        let mine = turn
        Task {
            await adjust(mine)
            if mine == turn { working = false }
        }
    }

    // Closed and opened afresh (if it is wanted), so the transcript starts empty.
    func reopen() { reopenWanted = true; refresh() }

    private func adjust(_ mine: Int) async {
        let current = listener
        while mine == turn {
            let want = owner?.micWanted ?? false
            if want == isOpen && !reopenWanted { return }
            reopenWanted = false; session += 1; isOpen = false
            endCapture()
            await current.cancel()              // releases the microphone
            guard mine == turn else { return }
            guard want, owner?.micWanted == true else { EarsLog.note("closed"); continue }
            guard await Listener.modelInstalled() else { owner?.earsNeedSpeechModel(); return }
            guard mine == turn, owner?.micWanted == true else { continue }
            do {
                let source = session
                try await current.start(onText: { [weak self] in self?.heard($0, from: source) },
                                        onWake: { [weak self] in self?.heardWake($0, from: source) }, wakeEar: owner?.wantsWakeEar ?? false,
                                        wantedNow: { [weak self] in
                                            guard let self else { return false }
                                            return self.allowed && self.session == source && self.owner?.micWanted == true
                                        })
                guard mine == turn, owner?.micWanted == true else { await current.cancel(); continue }
                isOpen = true; openedAt = Date(); failures = 0; listenMark = 0
                EarsLog.note(current.hearsEnglishWake ? "open, with the English wake listener" : "open")
                owner?.earsOpened()
            } catch {
                guard mine == turn else { return }
                if owner?.micWanted != true { continue }
                EarsLog.note("could not open: " + error.localizedDescription)
                // A device can be briefly missing (headphones, wake from sleep): try a few times.
                failures += 1
                if failures <= 3 {
                    retry.schedule(after: Double(1 << (failures - 1))) { [weak self] in
                        guard let self, self.turn == mine, self.owner?.micWanted == true else { return }
                        self.refresh()
                    }
                    return
                }
                owner?.earsFailed(error.localizedDescription, repeated: false)
                return
            }
        }
    }

    // A microphone that has stopped by itself, or never finished opening, is opened afresh.
    func checkHealth(now: Date) {
        guard allowed else { return }
        if working {
            // macOS may be waiting for the user to answer its microphone question.
            if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined { workingSince = now; return }
            guard now.timeIntervalSince(workingSince) > Self.patience else { return }
            EarsLog.note("stuck while opening or closing: starting over")
            let old = listener
            listener = Listener(); turn += 1; working = false; session += 1; isOpen = false; endCapture()
            Task { await old.cancel() }
            refresh()
        } else if isOpen && now.timeIntervalSince(openedAt) > 3 {
            guard let fault = listener.fault else {
                if now.timeIntervalSince(openedAt) > 15 { revivals = 0 }
                return
            }
            EarsLog.note("dead: " + fault)
            revivals += 1
            if revivals > 4 {
                revivals = 0
                owner?.earsFailed("The microphone keeps stopping. Check the input device in System Settings > Sound.", repeated: true)
                return
            }
            reopen()
        }
    }

    // MARK: What is said

    private func heard(_ transcript: String, from source: Int) {
        guard source == session, isOpen, owner?.isAnswering == false else { return }
        take(transcript, now: Date())
    }

    private func heardWake(_ transcript: String, from source: Int) {
        guard source == session, isOpen, owner?.isAnswering == false else { return }
        takeWake(transcript, now: Date())
    }

    // The English listener's words only ever wake it. What was asked comes from the chosen language's
    // recogniser, and from Whisper.
    func takeWake(_ transcript: String, now: Date) {
        guard let owner, !owner.inConversation, WakePhrase.command(in: transcript) != nil else { return }
        owner.earsWoke(now: now)
        prepare()                               // Whisper loads while the request is being said
        startCapture(now, from: max(listenMark, audioMark(5)))
        openedByWake = true
        owner.earsWereAddressed()
    }

    // Asleep: everything is ignored until the wake phrase. Awake: whatever is said is a request.
    func take(_ transcript: String, now: Date) {
        guard let owner else { return }
        let afterWake = WakePhrase.command(in: transcript)
        if !owner.inConversation {
            guard afterWake != nil else { return }
            owner.earsWoke(now: now)
            prepare()
            startCapture(now, from: max(listenMark, audioMark(5)))     // not the talk before it
            openedByWake = true
        }
        if afterWake != nil { owner.earsWereAddressed() }
        let said = afterWake ?? transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if !capturing {
            guard !WakePhrase.isNoise(said) else { return }
            startCapture(now)
        }
        if said != command {
            early?.task.cancel()
            command = said; changedAt = now; owner.earsShow(said)
        }
    }

    private func startCapture(_ now: Date, from mark: Int? = nil) {
        capturing = true; startedAt = now; changedAt = now; command = ""; openedByWake = false
        owner?.earsCapturing(true); owner?.earsShow("")
        // Speech starts a while before the first word is recognised.
        captureMark = mark ?? max(listenMark, audioMark(15))
    }

    func endCapture() {
        early?.task.cancel(); early = nil
        if capturing { owner?.earsCapturing(false) }
        capturing = false; command = ""
    }

    // Called off: whatever Whisper is writing down is no longer wanted.
    func forget() {
        guard transcribing else { return }
        hearing += 1; setTranscribing(false)
    }

    private func setTranscribing(_ on: Bool) { transcribing = on; owner?.earsTranscribing(on) }

    func stopWhisperIfIdle(now: Date) { whisper.stopIfIdle(now: now) }

    // Called a few times a second while a conversation can be heard: ends a request after a pause,
    // and restarts the transcriber now and then so its transcript stays small. `pretending`: a test
    // plays the part of the microphone.
    func listen(now: Date, pretending: Bool) {
        guard isOpen || pretending, let owner else { return }
        let voice = secondOpinion() ? voiceSince(capturing ? captureMark : listenMark) : nil
        if capturing {
            let pause = now.timeIntervalSince(changedAt), total = now.timeIntervalSince(startedAt)
            // Apple's text may stall on the other language while the user is still talking, so the
            // voice must have stopped too. In a noisy room a longer pause in the text is enough.
            let stopped = voice.map { $0.quiet > Self.quietAfterVoice || pause > Self.longPause } ?? true
            if !command.isEmpty && ((pause > Self.textPause && stopped && !owner.holding) || total > Self.longestRequest) { deliver(now: now) }
            else if command.isEmpty && total > Self.nothingSaid && !owner.holding { endCapture(); owner.earsShow(""); reopen() }
            // One local attempt per long utterance, after a real pause. Nothing
            // here may publish text, change listening state or submit a request.
            else if early == nil, total >= 6, pause >= 0.6, !command.isEmpty,
                    !owner.holding, !owner.saving, owner.inConversation, !owner.isAnswering,
                    let voice, voice.heard >= 2, voice.quiet >= 0.6, voice.quiet < Self.quietAfterVoice,
                    earlyEnabled(), let sound = takeAudio(captureMark),
                    AudioMemory.quietTail(sound, from: sound.count - AudioMemory.rate / 2) {
                let decode = self.decode
                early = Early(sound: sound, changed: changedAt, task: Task {
                    guard !Task.isCancelled else { return .heard(nil) }
                    return await decode(sound)
                })
            }
        } else if owner.holding {
            return
        } else if owner.inConversation && !transcribing, let voice, voice.heard >= Self.voiceNeeded, voice.quiet > Self.quietWithoutText {
            // A voice, but no text at all: Apple can give nothing for the other language.
            startCapture(now, from: listenMark)
            deliver(now: now)
        } else if now.timeIntervalSince(openedAt) > Self.freshAfter {
            reopen()
        }
    }

    // Ends what is being said now, as a click does.
    func finishUtterance(now: Date = Date()) { deliver(now: now) }

    // Hold to talk, let go: everything since the microphone opened is the request, even if Apple has
    // shown no words yet (Whisper writes it down). No pause is waited for.
    func released(now: Date = Date()) {
        if !capturing { startCapture(now, from: listenMark) }
        deliver(now: now)
    }

    // What was said is complete: ask Whisper what it was, if it's there.
    private func deliver(now: Date) {
        // Estimate the last voiced frame before ending capture. Never retain audio for timing.
        var voiceEnd: TimeInterval?
        if UsageLog.enabled, capturing, let v = voiceSince(captureMark), v.heard > 0,
           v.quiet.isFinite, v.quiet >= 0 {
            voiceEnd = ProcessInfo.processInfo.systemUptime - v.quiet
        }
        let said = command, woke = openedByWake
        let sound = secondOpinion() ? takeAudio(captureMark) : nil
        let reuse: Task<Recognition, Never>?
        if let candidate = early, let sound, candidate.changed == changedAt, !candidate.task.isCancelled,
           earlyEnabled(), owner?.saving == false, owner?.holding == false,
           AudioMemory.onlySilenceAdded(to: candidate.sound, final: sound) {
            reuse = candidate.task
            early = nil    // now owned by the confirmed request
        } else { reuse = nil }
        endCapture(); reopenWanted = true
        listenMark = audioMark(0)            // this sound is used up
        guard let sound else { owner?.earsHeard(said, now: now, voiceEnd: voiceEnd); return }
        hearing += 1; blind = said.isEmpty
        let mine = hearing
        setTranscribing(true)
        refresh()
        Task {
            let began = Date()
            var outcome = await reuse?.value
            guard mine == hearing, transcribing else { owner?.earsDropped("called off"); return }
            if outcome == nil || (checkedDecode == nil && outcome == .heard(nil)) { outcome = await decode(sound) }
            owner?.earsTook(whisper: Int(Date().timeIntervalSince(began) * 1000))
            guard mine == hearing, transcribing else { owner?.earsDropped("called off"); return }    // called off meanwhile
            setTranscribing(false)
            guard case .heard(let better) = outcome else {
                if case .review(let draft) = outcome { owner?.earsUncertain(draft, now:Date()) }
                return
            }
            if let better, SpeechQuality.conflictingNumbers(said,better) {
                owner?.earsUncertain(said, now:Date()); return
            }
            var words = better ?? said
            if said.isEmpty && Whisper.isPhantom(words) { words = "" }
            if let better, woke { words = WakePhrase.afterWake(better) }
            owner?.earsShow(words)
            owner?.earsHeard(words, now: Date(), voiceEnd: voiceEnd)
        }
    }
}
