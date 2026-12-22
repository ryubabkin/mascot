import Foundation

extension SelfTests {
    static func diagnostics(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-diagnostics" else { return }
        var failures = 0
        func check(_ name: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", name)
            if !ok { failures += 1 }
        }
        var grip = ContactCheck()
        let point = CGPoint(x: 100, y: 200)
        grip.sample(point, point)
        grip.sample(CGPoint(x: 103, y: 204), point, changed: true)
        grip.sample(point, point)
        let result = UsageLog.clean(grip.report(.pencil) ?? [:])
        check("middle contact mismatch survives a good last frame", result["misses"] as? Int == 1 &&
              result["gap_pt"] as? Double == 5 && result["pose_changes"] as? Int == 1 &&
              result["samples"] as? Int == 3 && result["x"] == nil)
        check("compare horizontal movement with film direction", ContactCheck.run(dx: -8, facing: 1)?["ok"] as? Bool == false &&
              ContactCheck.run(dx: 8, facing: 1)?["ok"] as? Bool == true && ContactCheck.run(dx: 0, facing: -1) == nil)
        var panel = ContactCheck()
        let target = CGRect(x: 10, y: 10, width: 66.5, height: 63)
        for frame in [target.offsetBy(dx: 0.9, dy: -0.9), target.offsetBy(dx: 1, dy: 0)] {
            panel.sample(frame.origin, target.origin, aligned: StickerCarry.near(frame, target))
        }
        check("fractional rounding on two axes is allowed but a full point on one is not",
              panel.report(.sticker)?["misses"] as? Int == 1 && (panel.report(.sticker)?["gap_pt"] as? Double ?? 0) > 1.2)
        let voice = VoiceCheck(uk: true, engine: "holos", voice: "secret", start: 10)
        let route = voice.playback(engine: "holos", voice: "secret", at: 10.25)
        check("language, selected voice and elapsed time", route["kind"] as? String == "uk" &&
              route["outcome"] as? String == "match" && route["ms"] as? Int == 250 &&
              voice.playback(engine: "holos", voice: "other", at: 11)["outcome"] as? String == "mismatch" &&
              voice.playback(engine: "apple", voice: "secret", at: 11)["outcome"] as? String == "mismatch" &&
              voice.playback(engine: nil, voice: nil, at: 11)["outcome"] as? String == "unverified")
        let model = Model(), defaults = UserDefaults.standard
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        model.usageLog = UsageLog(file: url)
        let old = defaults.object(forKey: "debug")
        defaults.set(false, forKey: "debug")
        let part = MorningPart(topic: "secret", text: "secret", slot: 2, slots: 3)
        model.tracePart(part, .planned)
        check("debug off writes nothing", !FileManager.default.fileExists(atPath: url.path))
        defaults.set(true, forKey: "debug")
        let now = Date(timeIntervalSince1970: 1800000000)
        model.record(route)
        let ordered = model.numberedParts([MorningPart(topic: "first", text: "secret"), part, MorningPart(topic: "third", text: "secret")])
        check("configured order survives numbering", ordered.map(\.slot) == [1,2,3] &&
              ordered.map(\.topic) == ["first", "secret", "third"] && ordered.allSatisfy { $0.slots == 3 })
        model.tracePart(part, .started)
        model.morningActive = (1, part, AudioProgress())
        model.pauseMorning()
        model.finishMorningPart(part, outcome: .spoken, now: now)
        model.facts = [Fact(n: 1, category: "feed", source: "secret", text: "secret", added: now)]
        model.pendingNews = NewsDelivery(numbers: [1], fromLook: true, audio: AudioProgress())
        model.screensAsleep = true
        model.desktopAvailabilityChanged(now: now)
        model.desktopAvailabilityChanged(now: now)
        model.inCallNow = true
        model.screensAsleep = false
        model.desktopAvailabilityChanged(now: now)
        check("waking into a call keeps updates on hold", model.inCallNow && model.unaskedHold(now: now) != nil)
        var shared = true
        model.screenShared = { shared }
        model.watchSharing(now: now)
        check("a shared screen holds updates even during a call", model.unaskedHold(now: now) == "a shared screen")
        model.inCallNow = false
        shared = false
        model.watchSharing(now: now)
        model.watchSharing(now: now.addingTimeInterval(3))
        UsageLog.settled()
        let log = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let entries = log.split(separator: "\n").compactMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }
        let topics = entries.filter { $0["event"] as? String == "briefing topic" }
        check("interrupted topic retains its slot", topics.compactMap { $0["outcome"] as? String } == ["planned", "planned", "planned", "started", "interrupted", "spoken"] &&
              topics.compactMap { $0["slot"] as? Int } == [1,2,3,2,2,2] && topics.allSatisfy { $0["total"] as? Int == 3 } && model.morningQueue.first?.slot == 2)
        let edges = entries.filter { $0["event"] as? String == "attention boundary" }
        check("sleep, call and sharing overlap without duplicate edges", edges.compactMap { $0["holds"] as? Int } == [1,3,2,6,4,0])
        check("interrupted notification survives until available", edges.first?["pending"] as? Int == 1 &&
              model.waitingFacts(now: now).map(\.n) == [1] && model.unaskedHold(now: now) != "a shared screen" &&
              entries.contains { $0["event"] as? String == "delivery" && $0["kind"] as? String == "interrupted" && $0["holds"] as? Int == 1 })
        model.pendingNews = NewsDelivery(numbers: [1], fromLook: true, audio: AudioProgress())
        model.newsAudioEnded(AudioProgress(failed: 1), stopped: false, now: now)
        model.pendingNews = NewsDelivery(numbers: [1], fromLook: true, audio: AudioProgress())
        model.newsAudioEnded(AudioProgress(), stopped: true, now: now)
        model.pendingNews = NewsDelivery(numbers: [1], fromLook: true, audio: AudioProgress())
        model.newsAudioEnded(AudioProgress(), stopped: false, now: now)
        model.pendingNews = NewsDelivery(numbers: [1], fromLook: true, audio: AudioProgress())
        model.newsAudioEnded(AudioProgress(finished: 1), stopped: false, now: now)
        let deliveries = (model.usageLog?.entries() ?? []).filter { $0["event"] as? String == "delivery" }
        check("feed playback distinguishes errors, cancellation, no sound and completion",
              deliveries.compactMap { $0["why"] as? String }.suffix(4) == ["failed","stopped","empty","finished"] &&
              deliveries.last?["detail"] as? String == "feed" && !String(describing: deliveries).contains("secret"))
        model.settleNews(.spoken, now: now.addingTimeInterval(1))
        check("a successful retry leaves the queue once", model.pendingNews == nil && model.facts.first?.told == now && model.waitingFacts(now: now).isEmpty)
        check("no topic, text or voice identifier", !log.isEmpty && !log.contains("secret"))
        defaults.set(old, forKey: "debug")
        try? FileManager.default.removeItem(at: url)
        exit(failures == 0 ? 0 : 1)
    }
}
