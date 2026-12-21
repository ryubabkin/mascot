import SwiftUI
import AppKit
import Combine
import AVFoundation
import WebKit
import EventKit

// Self-tests (Voice: listening, the wake phrase, speaking, Ukrainian, Whisper). Each is started by its own flag; see SelfTests.run.
@MainActor extension SelfTests {
    // "--selftest-speech <wav>" prints what would be spoken and, if the model is installed, transcribes a file.
    static func speech(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-speech" {
            var f = SpeechFilter()
            let reply = "Sure! Here's the **file**: `~/Programs/claude-assistant/build.sh`.\n```bash\nrm -rf build\n```\n- See [the docs](https://example.com/x) or https://example.org now. ⏰ Done.\n"
            var said: [String] = []
            for c in reply { said += f.feed(String(c)) }
            said += f.flush()
            said.forEach { print("say:", $0) }
            f.reset()
            let long = f.feed(String(repeating: "This sentence is filler for the length limit. ", count: 20)) + f.flush()
            print("long reply: sentences spoken \(long.count), last: \(long.last ?? "")")
            Task { @MainActor in
                if await Listener.modelInstalled() {
                    do { print("heard:", try await Listener.transcribe(file: URL(fileURLWithPath: args[2]))) }
                    catch { print("FAILED:", error.localizedDescription); exit(1) }
                } else { print("speech model: not installed, transcription skipped") }
                exit(0)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-wake <audio files...>" checks the wake phrase on text, then on transcribed audio.
    static func wake(_ args: [String]) {
        if args.count >= 2, args[1] == "--selftest-wake" {
            let cases: [(String, String?)] = [
                ("Hey Buddy, what time is it?", "what time is it?"), ("hey buddie open my notes", "open my notes"),
                ("Hello, Buddy.", ""), ("Okay, Buddy.", nil), ("OK Buddy, what time is it", nil), ("Hi Buddy, stop.", "stop."), ("We are done. Hey, Buddy. Go", "Go"),
                ("so anyway that was it hey buddy open the vault", "open the vault"), ("hey Buddy no sorry hey Buddy list files", "list files"),
                ("Buddy is my octopus", nil), ("I asked my buddy about it yesterday", nil), ("Hey Claude, what time is it?", nil),
                ("Жучку, котра година?", "котра година?"), ("Жучок, увімкни музику", "увімкни музику"), ("Привіт, Жучку. Яка погода", "Яка погода"),
                ("На сайті знайшли жучок", nil), ("Hey, close the window", nil)]
            var wrong = 0
            for (said, expected) in cases where WakePhrase.command(in: said) != expected {
                wrong += 1; print("WRONG:", said, "->", WakePhrase.command(in: said) ?? "nil")
            }
            print("text cases:", cases.count - wrong, "of", cases.count)
            Task { @MainActor in
                guard await Listener.modelInstalled() else { print("speech model: not installed for this process"); exit(wrong == 0 ? 0 : 1) }
                for path in args.dropFirst(2) {
                    do {
                        let both = try await Listener.transcribeBoth(file: URL(fileURLWithPath: path))
                        let woke = WakePhrase.command(in: both.text) != nil || (both.wake.map { WakePhrase.command(in: $0) != nil } ?? false)
                        print(URL(fileURLWithPath: path).lastPathComponent, "| heard:", both.text, "| English listener:", both.wake ?? "-", "|", woke ? "WAKES" : "(no wake)")
                    } catch { print("FAILED:", error.localizedDescription); exit(1) }
                }
                exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    static func playbackPosition(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-playback" else { return }
        var wrong = 0
        func check(_ what: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", what)
            if !ok { wrong += 1 }
        }
        let now = Date()
        var p = PlaybackPosition()
        p.begin(); p.stop()
        check("nothing queued counts as playback", p.take() == nil)
        p.begin(); p.started("Done."); p.finished("Done."); p.endInput(playing: false); p.stop()
        check("natural completion leaves no interruption", p.take() == nil)
        p.begin(); p.started("First."); p.finished("First."); p.stop(now: now)
        check("between phrases only the completed one is reported", p.take(now: now) == ["completed": "First."])
        p.begin(); p.started("не закінчив"); p.stop(now: now)
        check("old positions expire", p.take(now: now + 90) == nil)
        let long = String(repeating: "слово ", count: 100)
        p.begin(); p.started(long); p.finished(long); p.started(long); p.stop()
        let limited = p.take()
        check("both excerpts are bounded", limited?["completed"]?.count == 120 && limited?["partial"]?.count == 180)
        let m = Model()
        var requests: [[String: Any]] = []
        m.testSend = { if $0["type"] as? String == "user" { requests.append($0) } }
        m.deliverRequest("Tell me", canHold: true)
        m.speaker.playback.started("First."); m.speaker.playback.finished("First.")
        m.speaker.playback.started("А далі"); m.stop(now: true); m.hush()
        m.deliverRequest("Поясни це", canHold: true)
        check("Fn interruption survives repeated stop and preserves the actual request",
              requests.last?["text"] as? String == "Поясни це" &&
              requests.last?["playback"] as? [String: String] == ["completed": "First.", "partial": "А далі"])
        m.finish(); m.deliverRequest("Another question", canHold: true)
        check("position is sent only once", requests.last?["playback"] == nil)
        m.speaker.playback.started("Secret"); m.privateTalk = true; m.stop(now: true)
        m.deliverRequest("Continue", canHold: true)
        check("private material cannot enter a follow-up", requests.last?["playback"] == nil)
        m.finish(); m.newChat()
        m.deliverRequest("A fresh answer", canHold: true); m.speaker.playback.started("Old")
        m.newChat(); m.deliverRequest("Continue", canHold: true)
        check("new chat clears playback", requests.last?["playback"] == nil)
        m.speaker.playback.started("Old"); m.stop(now: true); m.overheardNext = true
        m.deliverRequest("Background words", canHold: true)
        check("overheard speech gets no position", requests.last?["playback"] == nil)
        exit(wrong == 0 ? 0 : 1)
    }

    // "--selftest-voice" drives the speaker silently: order, long sentences, stop and voice failure handling.
    static func voice(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-voice" {
            Task { @MainActor in
                let model = Model(), at = Date()
                let s = model.speaker; s.volume = 0
                model.facts = [1, 2, 3].map { Fact(n: $0, category: "feed", source: "Test", text: "Episode", added: at) }
                var wrong = 0, spoken: [String] = []
                func check(_ name: String, _ ok: Bool) {
                    print(ok ? "PASS" : "FAIL", name)
                    if !ok { wrong += 1 }
                }
                func prepare(_ text:String, _ uk:Bool) -> String {
                    SpeechPreparation.prepare(text,uk:uk) { value,_ in value.replacingOccurrences(of:"Claude",with:"Клод") }
                }
                let source = "Claude Opus 4.6?"
                check("spoken version and question",prepare(source,true) == "Клод Opus чотири крапка шість?" && source == "Claude Opus 4.6?")
                check("compact version",prepare("v1.2",false) == "version one dot two")
                check("units and versions",prepare("Version 1.06.12, 1 kg, 5 km/h.",false) == "Version one dot zero six dot twelve, 1 kilogram, 5 kilometers per hour.")
                let literal = "https://example.org/Claude/1.2.3 Claude.swift"
                check("literal spans",prepare(literal,true) == literal && prepare("4.6 °C",false) == "4.6 degrees Celsius")
                var log: [String] = [], states: [Bool] = [], started = Date()
                s.onSpoken = { engine, text in
                    log.append(engine); spoken.append(text)
                    print(String(format: "  %5.1f s  %@  (%d chars) %@", Date().timeIntervalSince(started), engine, text.count, String(text.prefix(50))))
                }
                let changed = s.onChange
                s.onChange = { changed?($0); states.append($0) }
                func wait(_ limit: Double) async {
                    let until = Date().addingTimeInterval(limit)
                    repeat { try? await Task.sleep(for: .milliseconds(200)) } while states.last == true && Date() < until
                }
                print("three sentences:"); started = Date(); s.warmUp()
                var cues = 0
                s.playback.begin()
                model.pendingNews = NewsDelivery(numbers: [1, 2], fromLook: true, audio: s.audioProgress)
                s.feed("First sentence.")
                s.cueNextPhrase { cues += 1 }
                s.feed("Here is the second one. And the third.")
                s.flush()
                check("only the opening is sent before playback", s.waitingForSynthesis == 2)
                check("a queued expression waits for playback", cues == 0)
                await wait(40)
                check("the expression fires once across speech pieces", cues == 1)
                print("  speaking states:", states, "| engines:", log)
                check("audio starts for every sentence in order", spoken == ["First sentence.", "Here is the second one.", "And the third."])
                check("the queue reports playback finished", states.last == false)
                check("one completed audio update delivers both stories", model.facts.prefix(2).allSatisfy { $0.delivery == .spoken } && model.pendingNews == nil)
                s.stop()
                check("completion follows the last real audio callback", s.playback.take() == ["completed": "And the third."])
                let sizes = Speaker.pieces(String(repeating: "this clause goes on, ", count: 30)).map(\.count)
                print("long sentence pieces:", sizes)
                check("long speech is split into bounded pieces", sizes.count > 1 && sizes.allSatisfy { (1...400).contains($0) })
                print("stop after the first sentence:"); log = []; states = []; started = Date()
                s.playback.begin()
                for i in 1...4 { s.feed("This is sentence number \(i), long enough to still be playing. "); s.flush() }
                while log.isEmpty && Date().timeIntervalSince(started) < 20 { try? await Task.sleep(for: .milliseconds(100)) }
                s.cueNextPhrase { cues += 1 }
                s.feed("This gesture should be cancelled.")
                s.flush()
                model.pendingNews = NewsDelivery(numbers: [3], fromLook: true, audio: s.audioProgress)
                check("long replies keep unsent pieces while the first clip plays", s.waitingForSynthesis >= 2)
                let beforeStop = log.count
                s.stop(); try? await Task.sleep(for: .seconds(4))
                check("interrupting real playback leaves the story untold", model.facts.last?.delivery == .interrupted && model.facts.last?.told == nil)
                check("stop remembers the audible piece alone", s.playback.take()?["partial"] == spoken.last && beforeStop == 1)
                print("  sentences started:", log.count, "| speaking now:", states.last ?? false)
                check("stop prevents further starts and gestures", s.waitingForSynthesis == 0 && cues == 1 && beforeStop > 0 && log.count == beforeStop && states.last == false)
                print("works after stop:"); log = []; states = []; started = Date()
                s.say("Back again."); await wait(30)
                print("  engines:", log)
                check("speaking resumes after stop", log.count == 1 && spoken.last == "Back again." && states.last == false)
                s.shutDown()
                try? await Task.sleep(for: .seconds(1))
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-uk <audio files...>": Ukrainian phrases, voice choice, then recognition of the files.
    static func uk(_ args: [String]) {
        if args.count >= 2, args[1] == "--selftest-uk" {
            UserDefaults.standard.setVolatileDomain(["language": "uk", "speak": true, "wake": false], forName: UserDefaults.argumentDomain); CharacterText.testing = CharacterText.original("octopus")   // never the user's own voice choice
            Task { @MainActor in
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                // Each language in a voice of its own, with Ukrainian chosen.
                let runs = Speaker.languageRuns("Привіт! How are you today? Добре, дякую. 42.")
                check("a reply that changes language is said in parts, each in a voice of its language", runs.map(\.ukrainian) == [true, false, true] && runs[2].text.hasSuffix("42.")
                      && !Speaker.speaksUkrainian("The weather is fine.") && Speaker.speaksUkrainian("Погода гарна у Lviv.") && Speaker.speaksUkrainian("42") && !Speaker.speaksUkrainian("Hello, I am Жучок, your helper.")
                      && Speaker.speaksUkrainian("Зустріч «Weekly Platform Sync with the Design Team» перенесли.") && Speaker.speaksUkrainian("Подія \"Quarterly business review planning\" о 15:00.")
                      && !Speaker.speaksUkrainian("The meeting «Нарада» moved to three.") && !Speaker.speaksUkrainian("«Weekly Platform Sync»")
                      && Speaker.languageRuns("Сьогодні сонячно.\nЗавтра дощ.").count == 1)
                check("a Ukrainian clause full of English names stays in the Ukrainian voice: counted by words, not letters",
                      Speaker.speaksUkrainian("З не китайських я бачила Inkling 2 Mini від Thinking Machines,") && Speaker.speaksUkrainian("Mistral з Європи та gpt-oss від OpenAI,")
                      && !Speaker.speaksUkrainian("Inkling 2 Mini from Thinking Machines, від"))
                let wakes: [(String, String?)] = [("Привіт, Жучку, котра година?", "котра година?"), ("Гей Жучок відкрий нотатки", "відкрий нотатки"),
                    ("Агов, Жучку. Яка погода", "Яка погода"), ("Жучку, яка погода", "яка погода"), ("Hey Buddy, what time is it?", "what time is it?"), ("У програмі знайшли жучок", nil), ("Привіт, як справи", nil)]
                check("Ukrainian and English wake phrases", wakes.allSatisfy { WakePhrase.command(in: $0.0) == $0.1 })
                // Renamed in Settings: the wake phrase, the vocative and he or she follow.
                CharacterText.testing = CharacterText(header: ["name": "Mia", "nameUk": "Мія", "voiceUk": "holos:Speaker_1"])
                check("renamed: \"Hey Mia\" and «Міє» call it, the old name doesn't", WakePhrase.command(in: "Hey Mia, stop") == "stop" && WakePhrase.command(in: "Міє, котра година?") == "котра година?"
                      && WakePhrase.command(in: "Привіт, Мія. Яка погода") == "Яка погода" && WakePhrase.command(in: "Hey Buddy, stop") == nil)
                check("names: Ukrainian vocatives", Persona.vocatives("Жучок").contains("жучку") && Persona.vocatives("Іван").contains("іване") && Persona.vocatives("Мурка").contains("мурко"))
                check("he or she follows the voice", Persona.gender == "male")
                CharacterText.testing = CharacterText.original("octopus")
                check("\"стоп\" by itself is the spoken stop; a goodbye goes to the conversation", ["Стоп.", "Жучку, стоп!"].allSatisfy(WakePhrase.isStop) && !["Дякую.", "До побачення, Жучку", "Стоп сервер Ollama", "Не треба"].contains(where: WakePhrase.isStop))
                check("hesitation is ignored", WakePhrase.isNoise("ем, ммм") && !WakePhrase.isNoise("так"))
                check("a Ukrainian voice is installed", Speaker.ukrainianVoice != nil)
                // The voice speaks at its own pace; the Settings speed is the player's, pitch kept.
                var wav = Data("RIFF".utf8); func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
                func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { wav.append(contentsOf: $0) } }
                u32(36 + 4800); wav.append(Data("WAVEfmt ".utf8)); u32(16); u16(1); u16(1); u32(24000); u32(48000); u16(2); u16(16)
                wav.append(Data("data".utf8)); u32(4800); wav.append(Data(count: 4800))
                let speedBefore = UserDefaults.standard.object(forKey: "speechSpeed"); UserDefaults.standard.set(1.3, forKey: "speechSpeed")
                let fast = Speaker.player(wav, engine: "supertonic"), asked = Speaker.request(id: 1, text: "Привіт.", engine: "supertonic", voice: "F1")
                let holos = Speaker.request(id: 2, text: "Привіт.", engine: "holos", voice: "Speaker_1"), holosPlayer = Speaker.player(wav, engine: "holos")
                UserDefaults.standard.set(2.5, forKey: "speechSpeed"); let capped = Speaker.player(wav, engine: "supertonic")
                UserDefaults.standard.set(1.0, forKey: "speechSpeed"); let plain = Speaker.player(wav, engine: "supertonic")
                UserDefaults.standard.set(speedBefore, forKey: "speechSpeed")
                check("Supertonic is asked for its own pace and the player speeds it up as set, pitch kept; other voices take the speed themselves",
                      holos["speed"] as? Double == 1.3 && holosPlayer?.enableRate == false && plain?.enableRate == false &&
                      asked["speed"] as? Double == 1 && fast?.enableRate == true && abs((fast?.rate ?? 0) - 1.3) < 0.001 && abs((capped?.rate ?? 0) - 1.6) < 0.001)
                var utc = DateComponents(); utc.year = 2026; utc.month = 12; utc.day = 1; utc.hour = 7; utc.minute = 46
                let moment = Calendar.current.date(from: utc)!
                check("app phrases switch language", Language.pick("a", "б") == "б")
                let s = Speaker(); s.volume = 0
                var wrongVoice = false
                s.onSpoken = { _, _ in wrongVoice = true }
                let failures = s.audioProgress.failed
                CharacterText.testing = CharacterText(header: ["voiceUk":"supertonic:F9", "voice":"kokoro:unknown"])
                s.say("Привіт!"); s.sayInItsLanguage("Hello.")
                s.simulateSpeechFailure(nil)
                s.simulateSpeechFailure(Data([0,1,2]))
                check("missing choices and failed synthesis or decoding stay silent",
                      !wrongVoice && !s.appleTalking && s.audioProgress.failed == failures + 4)
                CharacterText.testing = CharacterText(header: ["voiceUk":"supertonic:F1", "voice":"kokoro:af_bella"])
                check("language selects the saved voice independently of the active language",
                      Speaker.selected(true)?.voice == "F1" && Speaker.selected(false)?.voice == "af_bella")
                check("Ukrainian introductions keep Latin product names in one voice",
                      Speaker.speaksUkrainian("Компанія Anthropic випустила нову модель Claude Opus.") &&
                      Speaker.speaksUkrainian("Спробуй Claude Opus від Anthropic."))
                // Use real synthesis at zero volume, a synthetic event and no calendar access.
                do {
                    let alerts = Model(); alerts.testSend = { _ in }; alerts.speaker.volume = 0
                    var routes: [String] = []
                    alerts.speaker.onSpoken = { engine, _ in routes.append(engine) }
                    let title = "Claude Code Engineering Design Review"
                    alerts.waitingNotices = [Notice(id: "meeting|demo", heading: "Зустріч за п'ять хвилин", title: title, detail: "")]
                    alerts.notify(now: moment)
                    let start = Date()
                    while alerts.speaking && Date().timeIntervalSince(start) < 20 { try? await Task.sleep(for: .milliseconds(40)) }
                    check("calendar alert with English names plays only the selected Ukrainian engine", !routes.isEmpty && Set(routes) == ["supertonic"])
                    print("  calendar alert engines:", routes)
                    alerts.speaker.stop(); routes = []; alerts.clearAnswer(); alerts.notices = []
                    let fact = Fact(n: 42, category: "calendar", source: "calendar", text: "changed", added: moment, key: "calendar|demo|1")
                    alerts.calendarNames = ["demo": title]
                    _ = alerts.sayLooking("Подію перенесено.", item: fact, now: moment)
                    let changed = Date()
                    while alerts.speaking && Date().timeIntervalSince(changed) < 20 { try? await Task.sleep(for: .milliseconds(40)) }
                    print("  calendar change engines:", routes)
                    check("calendar changes stay in the selected Ukrainian voice including the English title", !routes.isEmpty && Set(routes) == ["supertonic"] && alerts.text.contains(title))
                    alerts.speaker.shutDown()
                }
                var spoken: [String] = [], speaking = false
                var heardAt: [Date] = []
                s.onSpoken = { engine, _ in spoken.append(engine); heardAt.append(Date()) }
                s.onChange = { speaking = $0 }
                s.warmUp(); try? await Task.sleep(for: .seconds(2))
                let began = Date(); s.say("Привіт! Я ваш помічник."); s.say("Зараз пів на третю.")
                while speaking && Date().timeIntervalSince(began) < 30 { try? await Task.sleep(for: .milliseconds(100)) }
                check("Ukrainian: both sentences use the expected voice", spoken == ["supertonic", "supertonic"])
                check("Ukrainian: playback ends", !speaking)
                print("  heard from: \(spoken), still speaking: \(speaking)")
                print(String(format: "  sound after %.2f s", heardAt.first?.timeIntervalSince(began) ?? -1))
                spoken = []; heardAt = []
                let longText = "Веселка з'являється, коли сонячне світло заломлюється в краплях дощу, відбивається від їхньої задньої стінки й знову заломлюється на виході."
                s.newReply(); let longStart = Date(); s.say(longText)
                while speaking && Date().timeIntervalSince(longStart) < 40 { try? await Task.sleep(for: .milliseconds(100)) }
                print(String(format: "  long sentence: sound after %.2f s, %d pieces", heardAt.first?.timeIntervalSince(longStart) ?? -1, spoken.count))
                do {
                    let intact = await compareOpening(s, head: "Ми вже закінчили першу частину — ", tail: "залишилася ще одна важлива перевірка.")
                    check("Ukrainian streaming keeps both pieces intact", intact)
                }
                // A sentence in the other language loads its selected model on demand.
                var overlapped = false, engines: [String] = []
                s.onSpoken = { engine, _ in engines.append(engine) }
                s.newReply(); let mixed = Date(); s.say("Привіт! How are you today, my friend? Добре, дякую, все гаразд.")
                while (speaking || engines.count < 3) && Date().timeIntervalSince(mixed) < 40 { if s.bothTalking { overlapped = true }; try? await Task.sleep(for: .milliseconds(10)) }
                print("  mixed-language engines:", engines)
                check("mixed-language playback uses each selected engine in order",
                      engines == ["supertonic", "kokoro", "supertonic"])
                check("mixed-language voices never overlap", !overlapped)
                s.onSpoken = { engine, _ in spoken.append(engine); heardAt.append(Date()) }
                spoken = []
                s.newReply(); s.say("Перше речення, яке досить довге."); s.say("Друге речення."); try? await Task.sleep(for: .milliseconds(300)); s.stop()
                try? await Task.sleep(for: .seconds(3))
                check("stop drops what is waiting", spoken.count <= 1 && !speaking)
                if let pid = ProcessInfo.processInfo.environment["CA_SHOW_MEMORY"], !pid.isEmpty {
                    let p = Process(), pipe = Pipe(); p.executableURL = URL(fileURLWithPath: "/bin/ps"); p.arguments = ["axo", "rss=,command="]; p.standardOutput = pipe
                    try? p.run()
                    let out = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    for line in out.split(separator: "\n") where line.contains("speak.mjs") && !line.contains("Buddy.app/Contents/MacOS/Buddy --self") {
                        if let kb = Int(line.split(separator: " ").first ?? "") { print("  speech helper memory: \(kb / 1024) MB") }
                    }
                }
                s.shutDown()
                if args.count > 2 {
                    guard await Listener.modelInstalled() else { print("  Ukrainian model: not installed for this app"); exit(1) }
                    for path in args.dropFirst(2) {
                        do { print("  \(URL(fileURLWithPath: path).lastPathComponent) heard: \(try await Listener.transcribe(file: URL(fileURLWithPath: path)))") }
                        catch { print("  FAILED:", error.localizedDescription); wrong += 1 }
                    }
                }
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    static func incrementalHearing(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-incremental" else { return }
        Task { @MainActor in
            var failures = 0
            func check(_ label: String, _ ok: Bool) {
                print(ok ? "PASS" : "FAIL", label)
                if !ok { failures += 1 }
            }
            let prefix = [Int16](repeating: 800, count: 6 * AudioMemory.rate) + [Int16](repeating: 0, count: 9600)
            let end = [Int16](repeating: 0, count: 9600)
            let first = AudioMemory.wav(prefix), final = AudioMemory.wav(prefix + end)
            let corrected = AudioMemory.wav(prefix + [1000] + end)
            check("rolling buffer replacement invalidates even equal durations",
                  !AudioMemory.onlySilenceAdded(to: first, final: AudioMemory.wav([-1] + Array(prefix.dropFirst()) + end)))
            check("too long a tail cannot be assumed silent", !AudioMemory.onlySilenceAdded(to: first, final: AudioMemory.wav(prefix + end + end)))
            check("new sound invalidates without Apple text", !AudioMemory.onlySilenceAdded(to: first, final: corrected))
            for mode in ["normal", "late sound", "correction", "stop", "cancel final", "short", "holding", "saving", "off", "noise", "retry", "disabled midway"] {
                let m = Model()
                var sent: [String] = [], attempts = 0, enabled = mode != "off"
                var data = mode == "noise" ? AudioMemory.wav(prefix + [1000]) : first
                var quiet = 0.65
                let now = Date(), t = now + (mode == "short" ? 2.0 : 7.0)
                m.testDeliver = { sent.append($0) }
                m.ears.earlyEnabled = { enabled }; m.secondOpinion = { true }
                m.voiceSince = { _ in (3, quiet) }; m.takeAudio = { _ in data }
                m.understand = { audio in
                    attempts += 1
                    if mode == "retry" && attempts == 1 { return nil }
                    if mode == "cancel final" { try? await Task.sleep(for: .milliseconds(90)) }
                    return audio == first ? "book at five" : "натомість о сьомій"
                }
                m.summon(now: now); m.holding = mode == "holding"; m.saving = mode == "saving"
                m.take("book", now: now); m.take("book at five", now: t - 0.65)
                m.ears.listen(now: t, pretending: true)
                m.ears.listen(now: t + 0.05, pretending: true)
                try? await Task.sleep(for: .milliseconds(20))
                let expected = !["short", "holding", "saving", "off", "noise"].contains(mode)
                check(mode + " never submits a provisional request", sent.isEmpty && attempts == (expected ? 1 : 0) && m.ears.capturing && !m.transcribing)
                if mode == "stop" {
                    m.sleep()
                    m.summon(now: t + 1); m.take("try again", now: t + 1)
                }
                if mode == "correction" { m.take("натомість о сьомій", now: t + 0.3) }
                if mode == "disabled midway" { enabled = false }
                data = mode == "late sound" ? corrected : final
                quiet = 1.4
                m.holding = false
                m.ears.listen(now: t + 2.5, pretending: true)
                if mode == "cancel final" {
                    m.sleep()
                    try? await Task.sleep(for: .milliseconds(130))
                    check("cancel during recognition drops late completion", sent.isEmpty && !m.transcribing && attempts == 1)
                } else {
                    try? await Task.sleep(for: .milliseconds(35))
                    let hit = mode == "normal"
                    check(mode + " delivers the confirmed request exactly once",
                          sent == [hit ? "book at five" : "натомість о сьомій"] && attempts == (expected && !hit ? 2 : 1))
                }
            }
            exit(failures == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }

    // "--selftest-hearing": when Whisper is asked, and what happens when it can't help. No microphone.
    static func hearing(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-hearing" {
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "uk", "followUp": 60.0, "screenshotOffers": false, "selectedText": false, "taskAlerts": false], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                var sent: [String] = [], asked = 0, t = Date()
                var answer: String? = "what time is it in Lviv", voice: (heard: Double, quiet: Double)? = nil, delay = 0.0
                let m = Model(); m.testDeliver = { sent.append($0) }
                m.secondOpinion = { true }; m.takeAudio = { _ in Data([1]) }; m.voiceSince = { _ in voice }
                m.understand = { _ in asked += 1; if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }; return answer }
                @MainActor func after(_ s: Double) { t = t.addingTimeInterval(s); m.tick(now: t) }
                @MainActor func settle() async { try? await Task.sleep(for: .milliseconds(120)) }
                // A headset going into call mode: the hardware is at 16 kHz while the node still says 44.1 kHz.
                if let hw = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
                   let stale = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1),
                   let stereo = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 2) {
                    check("no microphone tap while its format is changing", !Listener.tapFits(hardware: hw, tap: stale)
                          && !Listener.tapFits(hardware: hw, tap: stereo) && Listener.tapFits(hardware: hw, tap: hw))
                } else { check("test formats made", false) }
                m.summon(now: t); m.take("iCloud", now: t); after(2); await settle()
                check("Whisper's words are used instead of Apple's", sent == ["what time is it in Lviv"] && asked == 1 && !m.transcribing)
                answer = nil; m.take("котра година", now: t); after(2); await settle()
                check("if Whisper can't help, Apple's words are used", sent.last == "котра година" && sent.count == 2)
                answer = "late words"; voice = (2, 0.3); m.take("what is", now: t); after(2); await settle()
                check("a pause in Apple's text doesn't cut off someone still talking", sent.count == 2)
                voice = (3, 1.5); after(0.1); await settle()
                check("once the voice stops too, it is sent", sent.last == "late words" && sent.count == 3)
                voice = (3, 0.1); m.take("noisy room", now: t); after(4.5); await settle()
                check("in a noisy room a long pause is enough", sent.count == 4)
                answer = "play something in English"; voice = (1.5, 2.5); after(1); await settle()
                check("a voice that Apple gives no text for still reaches Whisper", sent.last == "play something in English" && sent.count == 5)
                voice = (0.2, 5); after(1); await settle(); check("a click or a cough doesn't", sent.count == 5)
                answer = nil; voice = (1.5, 2.5); let before = asked; after(1); await settle(); voice = nil
                check("noise Whisper finds no words in sends nothing", sent.count == 5 && asked == before + 1)
                answer = "Thank you."; voice = (1.5, 2.5); after(1); await settle(); voice = nil
                check("nor a made-up \"thank you\" from noise: the conversation goes on", sent.count == 5 && m.awake)
                delay = 0.4; answer = "too late"; m.take("stop me", now: t); after(2)
                check("while it listens back, the microphone is closed and it thinks", m.transcribing && !m.micWanted && m.mood(at: Date().addingTimeInterval(5)) == .thinking)
                m.clicked(); try? await Task.sleep(for: .milliseconds(700))
                check("a click calls it off", sent.count == 5 && !m.awake && !m.transcribing)
                delay = 0; answer = "Стоп!"; m.summon(now: t); m.take("sure sir", now: t); after(2); await settle()
                check("a stop in Whisper's words ends attending", sent.count == 5 && !m.awake)
                answer = "Привіт, Клоуд! Яка погода?"; m.take("Hey Buddy yakaza", now: t); after(2); await settle()
                check("the wake phrase is cut from Whisper's text", sent.last == "Яка погода?")
                check("however it spelled the name", WakePhrase.afterWake("Hey Glode, take a note.") == "take a note." && WakePhrase.afterWake("Привет, Клот. Відкрий Obsidian") == "Відкрий Obsidian" && WakePhrase.afterWake("Hey Klood") == "")
                m.secondOpinion = { false }; let n = asked; m.take("without it", now: t); after(2)
                check("switched off, Whisper isn't asked", asked == n && sent.last == "without it")
                check("a relative of Ukrainian means Ukrainian", Whisper.language(of: ["detected_language": "russian", "language_probabilities": ["en": 0.007, "uk": 0.002]]) == ("uk", true)
                    && Whisper.language(of: ["detected_language": "japanese", "language_probabilities": ["en": 0.04, "uk": 0.006]]) == ("en", true)
                    && Whisper.language(of: ["detected_language": "english"]) == ("en", false))
                check("what it doubts is speech is dropped", Whisper.words(in: ["text": " Дякую.", "segments": [["text": " Дякую.", "no_speech_prob": 0.9]]]) == nil
                    && Whisper.words(in: ["text": " [BLANK_AUDIO]"]) == nil && Whisper.words(in: ["text": Whisper.names]) == nil
                    && Whisper.words(in: ["text": "x", "segments": [["text": " Hello", "no_speech_prob": 0.01], ["text": " there.\n", "no_speech_prob": 0.1]]]) == "Hello there.")
                let memory = AudioMemory()
                func tone(_ seconds: Double, _ loud: Float) { for i in 0..<Int(seconds * 10) { memory.add((0..<1600).map { loud * sin(Float($0 + i) * 0.3) }) } }
                tone(2, 0.003); let mark = memory.mark(back: 0); tone(1, 0.2); tone(2, 0.003)
                let heard = memory.voice(since: mark)
                check("it knows when a voice was heard and how long ago it stopped", abs(heard.heard - 1) < 0.25 && abs(heard.quiet - 2) < 0.25)
                let wav = memory.wav(from: mark)
                check("the sound since a mark is a 16 kHz WAV", wav?.count == 44 + 3 * 16_000 * 2 && wav?.prefix(4) == Data("RIFF".utf8))
                tone(100, 0.003)
                check("only about the last minute is remembered", (memory.wav(from: 0)?.count ?? 0) <= 44 + 66 * 16_000 * 2)
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    // Synthetic speech goes straight from the existing local voice helper to
    // Whisper. No microphone, real commands, transcripts or audio files.
    private static func compareWhisper(_ whisper: Whisper) async -> Bool {
        let voice = NodeHelper(script: "speak.mjs", dirKey: "CATTSDir", dirVariable: "CA_TTS_DIR", logName: "speech.log")
        defer { voice.stop() }
        do { try voice.start() } catch { return false }
        var id = 0
        @MainActor func samples(_ line: String, uk: Bool) async -> [Int16]? {
            id += 1
            var wav: Data?, done = false
            voice.onMessage = { message in
                guard message["id"] as? Int == id else { return }
                done = true
                if let encoded = message["audio"] as? String { wav = Data(base64Encoded: encoded) }
            }
            voice.send(["id": id, "text": line, "engine": uk ? "supertonic" : "kokoro",
                        "voice": uk ? "F2" : "af_heart", "speed": 1])
            let limit = Date() + 45
            while !done && voice.running && Date() < limit { try? await Task.sleep(for: .milliseconds(20)) }
            voice.onMessage = nil
            guard let wav, wav.count > 48 else { return nil }
            // The helper produces a 44-byte header followed by mono 16-bit PCM.
            return wav.withUnsafeBytes { raw -> [Int16]? in
                let rate = Int(raw.loadUnaligned(fromByteOffset: 24, as: UInt32.self))
                guard rate >= AudioMemory.rate else { return nil }
                let count = (raw.count - 44) / 2
                var out: [Int16] = []
                for i in 0..<(count * AudioMemory.rate / rate) {
                    let pos = i * rate, j = pos / AudioMemory.rate, fraction = pos % AudioMemory.rate
                    let a = Int(raw.loadUnaligned(fromByteOffset: 44 + 2 * j, as: Int16.self))
                    let b = Int(raw.loadUnaligned(fromByteOffset: 44 + 2 * min(count - 1, j + 1), as: Int16.self))
                    out.append(Int16(a + (b - a) * fraction / AudioMemory.rate))
                }
                return out
            }
        }
        func tokens(_ text: String) -> [String] {
            text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        }
        func distance(_ a: [String], _ b: [String]) -> Int {
            var row = Array(0...b.count)
            for (i, word) in a.enumerated() {
                var next = [i + 1]
                for (j, other) in b.enumerated() {
                    next.append(min(row[j] + (word == other ? 0 : 1), row[j + 1] + 1, next[j] + 1))
                }
                row = next
            }
            return row[b.count]
        }
        let cases = [
            ("en", "Please read the next sentence.", ""),
            ("en", "I need a short summary of the meeting with Maria in London last Friday. Include the names of the two people who will review the report before we send it.", ""),
            ("en", "Tell me how long it takes to travel from London to Oxford on a Friday afternoon if we leave the office at five.", "Actually, make that seven and start in Cambridge."),
            ("uk", "Прочитай наступне речення.", ""),
            ("uk", "Підготуй короткий підсумок зустрічі з Оленою у Львові минулої п’ятниці. Додай імена двох людей, які перевірять звіт перед відправленням.", ""),
            ("uk", "Підкажи, скільки часу потрібно на дорогу від Києва до Львова, якщо ми виїдемо у п’ятницю о п’ятій годині.", "Ні, краще о сьомій, і виїжджаємо з Вінниці.")
        ]
        var ok = true
        for (language, initial, correction) in cases {
            guard var audio = await samples(initial, uk: language == "uk") else { return false }
            let quiet = [Int16](repeating: 0, count: AudioMemory.rate * 6 / 10)
            audio += quiet
            let preview = AudioMemory.wav(audio)
            if !correction.isEmpty {
                guard let extra = await samples(correction, uk: language == "uk") else { return false }
                audio += extra + quiet
            }
            let full = AudioMemory.wav(audio + quiet)
            let start = ProcessInfo.processInfo.systemUptime
            guard let original = await whisper.transcribe(full) else { return false }
            let baseline = ProcessInfo.processInfo.systemUptime - start
            // Exercise the real endpoint and cancellation logic with a simulated
            // microphone. The normal conversation and every tool are disconnected.
            let m = Model(), began = Date(), resume = !correction.isEmpty
            let seconds = Double(preview.count - 44) / (2 * Double(AudioMemory.rate))
            var captured = preview, quietFor = 0.6, calls = 0, delivered: [String] = []
            var usedFallback = false
            m.testSend = { _ in }; m.testDeliver = { delivered.append($0) }
            m.secondOpinion = { true }; m.ears.earlyEnabled = { true }
            m.takeAudio = { _ in captured }
            m.voiceSince = { _ in (seconds - 0.6, quietFor) }
            m.understand = { data in
                calls += 1
                let decoded = await whisper.transcribe(data)
                if decoded == nil && !Task.isCancelled { usedFallback = true }
                return decoded
            }
            m.summon(now: began); m.take("start", now: began)
            m.take(initial, now: began + seconds - 0.65)
            m.ears.listen(now: began + seconds, pretending: true)
            let expected = seconds >= 6
            try? await Task.sleep(for: .milliseconds(resume ? 200 : 600))
            guard calls == (expected ? 1 : 0), delivered.isEmpty else { return false }
            if resume {
                m.take(initial + " " + correction, now: began + seconds + 0.2)
                try? await Task.sleep(for: .seconds(1.2))
            }
            captured = full; quietFor = 1.25
            let endpoint = ProcessInfo.processInfo.systemUptime
            m.ears.listen(now: began + seconds + (resume ? 1.5 : 0.6), pretending: true)
            while m.transcribing && ProcessInfo.processInfo.systemUptime - endpoint < 30 {
                try? await Task.sleep(for: .milliseconds(5))
            }
            let final = ProcessInfo.processInfo.systemUptime - endpoint
            guard delivered.count == 1, let answer = delivered.first, !usedFallback,
                  calls == (resume && expected ? 2 : 1) else { return false }
            let reference = tokens(initial + " " + correction), before = tokens(original), after = tokens(answer)
            let delta = distance(before, after)
            let correct = correction.isEmpty || after.suffix(3) == before.suffix(3)
            if !correct { ok = false }
            print(String(format: "%@ %.1fs correction=%d baseline=%.0fms endpointWait=%.0fms calls=%d words=%d errors=%d/%d changed=%d",
                  language, Double(audio.count) / Double(AudioMemory.rate), resume ? 1 : 0, baseline * 1000,
                  final * 1000, calls, reference.count, distance(reference, before), distance(reference, after), delta))
            fflush(stdout)
        }
        return ok
    }

    // "--selftest-whisper <audio dir>": the real Whisper on recorded lines, and that it stops.
    static func whisper(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-whisper" {
            Task { @MainActor in
                let whisper = Whisper()
                var began = Date()
                guard await whisper.ready() else { print("FAILED: not ready"); exit(1) }
                print(String(format: "ready in %.1f s", Date().timeIntervalSince(began)))
                if args[2] == "--synthetic" {
                    let ok = await compareWhisper(whisper)
                    whisper.stop()
                    exit(ok ? 0 : 1)
                }
                for file in args[2].split(separator: ",").map(String.init) {
                    began = Date()
                    let words = await whisper.transcribe((try? Data(contentsOf: URL(fileURLWithPath: file))) ?? Data())
                    print(URL(fileURLWithPath: file).lastPathComponent, String(format: "%.2f s", Date().timeIntervalSince(began)), words ?? "(nothing)")
                }
                var silence = AudioMemory.wav([Int16](repeating: 0, count: 48_000))
                print("silence ->", await whisper.transcribe(silence) ?? "(nothing)")
                silence = Data()
                if args.count == 3 && ProcessInfo.processInfo.environment["CA_HOLD"] == "1" { print("holding"); fflush(stdout); try? await Task.sleep(for: .seconds(60)) }
                whisper.stop(); try? await Task.sleep(for: .seconds(1))
                exit(0)
            }
            RunLoop.main.run()
        }
    }

    static func streamedOpening(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-opening" else { return }
        var failures = 0
        func check(_ label: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", label)
            if !ok { failures += 1 }
        }
        for (start, rest) in [
            ("Yes, the first tests passed,", "and the second set is running."),
            ("I moved the meeting to Friday", "because the room was booked."),
            ("We have finished the first stage —", "the next one starts tomorrow."),
            ("Так, зустріч перенесли на п’ятницю,", "а час залишився без змін."),
            ("Перевірка всіх файлів уже завершилася", "але я ще чекаю на відповідь."),
            ("Ми вже закінчили першу частину —", "залишилася ще одна.")
        ] {
            let text = start + " " + rest
            for width in [1, 3, 7] {
                var filter = SpeechFilter(), words: [String] = []
                var tail = text[...]
                while !tail.isEmpty {
                    words += filter.feed(String(tail.prefix(width)))
                    tail = tail.dropFirst(width)
                }
                check("early opening at stride \(width) for \(start)", words == [start] && filter.held == rest)
                words += filter.flush()
                check("all words once", words.joined(separator: " ") == text)
            }
        }
        for text in ["Yes, ", "Так, ", "The total is 1,234.56 at 10:30 ", "The rate in м. Київ is 2,75 ",
                     "Hong Kong and American ", "The forecast looks so much better ",
                     "We should check [the project, ", "We should check (the project, ",
                     "Here is the new project https://example.org/a, ", "The next stop is Dr. Smith ",
                     "We finished this part because", "  ```swift\nlet text = something, "] {
            var filter = SpeechFilter()
            check("hold incomplete or unsafe phrase", filter.feed(text).isEmpty)
        }
        var filter = SpeechFilter()
        for (head, tail) in [("The first check is complete,", " as expected, and we can now review the next result."),
                             ("Першу перевірку завершено,", " як і планували, а наступна вже виконується.")] {
            let parts = Speaker.pieces(head + tail)
            check("long opening takes the first substantial pause and keeps every word", parts.first == head && parts.joined(separator: " ") == head + tail)
        }
        check("full sentence already available", filter.feed("I moved the meeting to Friday because the room was booked. ") ==
              ["I moved the meeting to Friday because the room was booked."])
        filter.reset()
        check("early opening uses the same budget", filter.feed("Yes, the first tests passed, ").count == 1 &&
              (filter.feed(String(repeating: "word ", count: 90)) + filter.flush()).count == 1 && filter.cutShort)
        filter.reset()
        check("stop releases no old words", filter.flush().isEmpty && !filter.cutShort)
        exit(failures == 0 ? 0 : 1)
    }

    // Reproduce a one-second wait for the end of one sentence. In these two
    // fixtures the previous filter waited for flush. Both paths use real muted
    // synthesis, reporting the first playback callback, not enqueue time.
    static func compareOpening(_ s: Speaker, head: String, tail: String) async -> Bool {
        let oldSpoken = s.onSpoken, oldChange = s.onChange
        defer { s.onSpoken = oldSpoken; s.onChange = oldChange; s.onPhase = nil }
        var valid = true
        for early in [false, true] {
            s.newReply()
            var words: [String] = [], started: Date?, busy = false
            s.onChange = { busy = $0 }
            s.onSpoken = { _, text in words.append(text) }
            s.onPhase = { if $0 == "playback" { started = Date() } }
            let began = Date()
            if early { s.feed(head) }
            try? await Task.sleep(for: .seconds(1))
            if early { s.feed(tail); s.flush() } else { s.say(head + tail) }
            while busy && Date().timeIntervalSince(began) < 25 { try? await Task.sleep(for: .milliseconds(20)) }
            let delay = started?.timeIntervalSince(began) ?? -1
            print(String(format: "  opening %@ %.3f s, %d pieces", early ? "stream" : "wait", delay, words.count))
            valid = valid && !busy && delay >= 0 && words.joined(separator: " ") == head + tail && words.count == 2
        }
        return valid
    }

    // "--selftest-speech-delay": how long until sound, and any gaps between pieces (volume 0, real helper).
    static func speechDelay(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-speech-delay" {
            Task { @MainActor in
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                let long = "Bruce Lee was a Hong Kong and American martial artist, actor, filmmaker, and philosopher, who is widely considered the most influential martial artist of all time."
                let opening = Speaker.pieces(long)[0]
                let replies = [opening, "That's 416.5.", "You have three events today, and the next one is the planning meeting at ten.", long,
                    "I couldn't find a current rate today so the newest figure I have is from the national bank and it was published yesterday morning for the euro", long + " " + long]
                for text in replies {
                    let pieces = Speaker.pieces(text)
                    // nothing lost or added by cutting
                    if pieces.joined(separator: " ").filter({ !$0.isWhitespace }) != text.filter({ !$0.isWhitespace }) { check("pieces keep all the text", false) }
                }
                let question = "Хочеш, щоб я зараз стерла попередній малюнок і намалювала новий?"
                check("a short Ukrainian question keeps its final cue", Speaker.pieces(question) == [question]
                      && Speaker.pieces(String(question.dropLast()) + ".").count > 1)
                check("a first piece stays short", replies.allSatisfy { Speaker.pieces($0).first!.count <= 90 })
                check("later pieces may grow, never past 400", replies.allSatisfy { Speaker.pieces($0).allSatisfy { $0.count <= 400 } })
                print("  long sentence cut as:", Speaker.pieces(long))
                var f = SpeechFilter()
                let early = f.feed("Bruce Lee was a martial artist, ")
                check("the first clause is spoken before the sentence ends", early == ["Bruce Lee was a martial artist,"])
                check("a short opening is not cut off", { var g = SpeechFilter(); return g.feed("Yes, ").isEmpty }())
                func ready(_ text: String) -> Bool {
                    var filter = SpeechFilter(); _ = filter.feed(text)
                    return filter.completeOpening
                }
                check("only a complete opening can go before a slow tool",
                      ready("I’ll look it up.") && ready("Зараз перевірю.") &&
                      ["Still writing", "Ask Dr.", "At вул.", "Version 3.", "Read [this.", "Open https://example.", "Use `code."].allSatisfy { !ready($0) })
                let s = Speaker(); s.volume = 0
                var phases: [String] = []
                s.onPhase = { phases.append($0) }
                s.phase("phrase"); s.phase("phrase"); s.phase("buffer"); s.phase("playback")
                s.stop(); s.phase("cue")
                check("timings fire once and stop with the reply", phases == ["phrase", "buffer", "playback"])
                var starts: [(at: Date, text: String)] = [], speaking = false
                s.onSpoken = { _, t in starts.append((Date(), t)) }
                s.onChange = { speaking = $0 }
                phases = []
                s.onPhase = { phases.append($0) }
                let priorDebug = UserDefaults.standard.object(forKey: "debug")
                UserDefaults.standard.set(true, forKey: "debug")
                var routes = [[String: Any]]()
                s.onRoute = { routes.append($0) }
                s.warmUp(); s.say("Ready.", always: true)
                let deadline = Date().addingTimeInterval(30)
                while speaking && Date() < deadline { try? await Task.sleep(for: .milliseconds(20)) }
                UserDefaults.standard.set(priorDebug, forKey: "debug")
                s.onRoute = nil
                check("muted playback confirms the selected English route",
                      routes.count == 1 && routes.first?["kind"] as? String == "en" &&
                      routes.first?["outcome"] as? String == "match" && routes.first?["ms"] is Int)
                check("warm-up finished before timing", !speaking && !starts.isEmpty)
                check("an unrelated alert cannot supply a previous reply's buffer or playback", phases.isEmpty)
                s.newReply()
                s.feed("I will check now.")
                try? await Task.sleep(for: .milliseconds(400))
                let earlySentence = s.heldWords.isEmpty
                s.stop()
                s.newReply(); s.feed("A new file."); s.feed("swift")
                try? await Task.sleep(for: .milliseconds(350))
                check("a paused complete opening goes early and a continuing filename stays together", earlySentence && s.heldWords == "A new file.swift")
                s.stop()
                let intact = await compareOpening(s, head: "I moved the meeting to Friday because ", tail: "the room was booked for Thursday.")
                check("English streaming keeps both pieces intact", intact)
                var baseline: Double?
                for text in replies {
                    starts = []
                    s.newReply()
                    phases = []
                    var buffered: Date?
                    s.onPhase = { phases.append($0); if $0 == "buffer" { buffered = Date() } }
                    var cueStarts: [String] = []
                    let began = Date()
                    s.say(text, cue: { cueStarts.append(starts.isEmpty ? (phases.last ?? "none") : "late") })
                    var gaps: [Double] = [], lastEnd: Date?, seen = 0
                    while speaking && Date().timeIntervalSince(began) < 60 {
                        if starts.count > seen {
                            if let end = lastEnd { gaps.append(max(0, starts[seen].at.timeIntervalSince(end))) }
                            seen = starts.count
                            lastEnd = starts[seen - 1].at.addingTimeInterval(s.playingSeconds)
                        }
                        try? await Task.sleep(for: .milliseconds(20))
                    }
                    check("speech starts and finishes within a minute", !starts.isEmpty && !speaking)
                    let delay = starts.first?.at.timeIntervalSince(began) ?? 60
                    check("first local playback within two seconds", delay < 2)
                    if let buffered, let start = starts.first {
                        let synthesis = buffered.timeIntervalSince(began), playback = start.at.timeIntervalSince(buffered)
                        check("buffer precedes playback", synthesis >= 0 && playback >= 0)
                        print(String(format: "  synthesis %.3f s, buffer to playback %.3f s", synthesis, playback))
                    }
                    check("queued pieces play once in order", starts.map { $0.text } == Speaker.pieces(text))
                    check("cue fires with the first playback only", cueStarts == ["playback"])
                    if text == opening { baseline = delay }
                    if text == replies.last {
                        check("long batch exercises the same opening with several later clips",
                              starts.first?.text == opening && starts.count >= 4)
                        // Allow scheduling noise, but not a second full synthesis before the first clip.
                        check("later synthesis does not hold up the first clip",
                              baseline.map { delay <= $0 * 1.5 + 0.25 } ?? false)
                    }
                    check("first buffer and playback are measured once", phases == ["phrase", "buffer", "playback"])
                    print(String(format: "  %3d chars: sound after %.2f s | %d pieces | gaps between them: %@", text.count,
                        starts.first?.at.timeIntervalSince(began) ?? -1, starts.count, gaps.map { String(format: "%.2f", $0) }.joined(separator: " ") as NSString))
                }
                s.shutDown(); try? await Task.sleep(for: .seconds(1))
                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }
}
