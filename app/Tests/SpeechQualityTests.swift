import Foundation

@MainActor extension SelfTests {
    static func speechQuality(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-speech-quality" else { return }
        Task { @MainActor in
            var failures = 0
            func check(_ name:String, _ ok:Bool) {
                if !ok { failures += 1 }
                print(ok ? "PASS":"FAIL",name)
            }
            let loop = "a second time a second time a second time"
            check("decoder loop",SpeechQuality.loop(loop) && !SpeechQuality.loop("yes yes yes") && !SpeechQuality.loop("ще раз ще раз"))
            let rows = [["start":0.1,"end":2.2,"text":"так"],["start":2.0,"end":3.0,"text":"ghost"],["start":1.0,"end":0.9,"text":"invalid"]]
            let clean = Whisper.parts(in:["segments":rows],duration:2)
            check("clamp clipped end and reject invalid tails",clean.count == 1 && clean.first?.end == 2)
            check("different amounts",SpeechQuality.conflictingNumbers("15 хв","16 хв") && !SpeechQuality.conflictingNumbers("15 хв","15 min"))
            var attempts = [String]()
            let uncertain = try? await SpeechQuality.decode(duration:2,prompt:"GitHub") { language,hints in
                attempts.append(language+hints)
                return ["detected_language":"ru","segments":[["start":0.0,"end":1.5,"text":language=="auto" ? "15" : "16","avg_logprob": -1.5]]]
            }
            check("one shared retry and no silent correction",attempts == ["autoGitHub","uk"] && uncertain == .review("15"))
            attempts = []
            let good = try? await SpeechQuality.decode(duration:1.2,prompt:"GitHub") { language,hints in
                attempts.append(language)
                return ["detected_language":"uk","text":"Так, відкрий GitHub"]
            }
            check("code switching stays fast",attempts == ["auto"] && good == .heard("Так, відкрий GitHub"))
            attempts = []; var now = "", why = ""
            let ask = { (detected: String) in { (language: String, _: String) async throws -> [String: Any] in
                attempts.append(language); return ["detected_language": detected, "text": "said in " + language] } }
            let same = try? await SpeechQuality.decode(duration:2,prompt:"",expected:"uk",spoken:{ now = $0 },request:ask("russian"))
            check("the language last spoken is given first, and a close relative needs no second try",attempts == ["uk"] && same == .heard("said in uk") && now == "uk")
            attempts = []
            let turned = try? await SpeechQuality.decode(duration:2,prompt:"",expected:"uk",again:{ why = $0 },spoken:{ now = $0 },request:ask("english"))
            check("another language is heard as that language, and expected next",attempts == ["uk","en"] && turned == .heard("said in en") && now == "en" && why == "other language")
            let silence = AudioMemory.wav(Array(repeating:0,count:32000))
            let noise = AudioMemory.wav((0..<32000).map { $0 % 2 == 0 ? 500 : -500 })
            check("silence and stationary noise",SpeechQuality.stationary(silence) && SpeechQuality.stationary(noise))
            check("preserve brief voice onset",!SpeechQuality.stationary(AudioMemory.wav(Array(repeating:1000,count:4000)+Array(repeating:0,count:12000))))
            let m = Model()
            var sent = false
            m.testSend = { _ in sent = true }
            m.earsUncertain("Note 15",now:Date())
            check("ambiguous words never trigger shortcuts",m.typing && m.typed == "Note 15" && !sent)
            print("failures:",failures); exit(failures == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }
}
