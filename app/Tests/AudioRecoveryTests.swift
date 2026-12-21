import Foundation

@MainActor extension SelfTests {
    static func audioRecovery(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-audio-recovery" else { return }
        Task { @MainActor in
            var failures = 0
            func check(_ name:String, _ ok:Bool) {
                if !ok { failures += 1 }
                print(ok ? "PASS":"FAIL",name)
            }
            let pulse = Pulse()
            for t in 0...10 { pulse.beat(zero:true,now:Double(t)) }
            check("stuck stream",pulse.health(now:10) == .zeroes)
            check("disconnected device",pulse.health(now:13) == .missing)
            pulse.beat(now:14)
            check("quiet room",pulse.health(now:14) == .normal)
            let route = RouteRecovery()
            var calls = [Int]()
            for i in 0...5 { route.schedule(after:0.01) { calls.append(i) } }
            try? await Task.sleep(for:.milliseconds(80))
            check("one restart per route burst",calls == [5])
            route.schedule(after:0.01) { calls.append(6) }
            route.cancel()
            try? await Task.sleep(for:.milliseconds(60))
            check("close cancels pending reopen",calls == [5])
            let m = Model(), now = Date()
            let s = m.speaker
            s.volume = 0
            m.facts = [Fact(n:1,category:"feed",source:"Test",text:"Episode",added:now)]
            let before = s.audioProgress
            m.pendingNews = NewsDelivery(numbers:[1],fromLook:true,audio:before)
            s.simulateSpeechFailure(AudioMemory.wav(Array(repeating:0,count:16000)),voice:"F1")
            m.newsAudioEnded(s.audioProgress,stopped:false,now:now)
            check("wrong voice never starts or earns a receipt",!m.speaking && s.audioProgress.failed == before.failed+1 &&
                s.audioProgress.finished == before.finished && m.facts.first?.told == nil)
            print("failures:",failures); exit(failures == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }
}
