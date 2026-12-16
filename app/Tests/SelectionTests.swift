import AppKit
import ApplicationServices

extension SelfTests {
    static func selection(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-selection" else { return }
        Task { @MainActor in
            UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en",
                "selectedText": true, "judge": false, "debug": false], forName: UserDefaults.argumentDomain)
            var wrong = 0
            func check(_ name: String, _ ok: Bool) {
                print(ok ? "PASS" : "FAIL", name)
                if !ok { wrong += 1 }
            }
            let passage = "Київ 🌻\nSecond line."
            var reads = 0, ranges = 0
            @MainActor func field(_ direct: String? = nil, secure: Bool = false, length: Int? = nil) -> String? {
                var span = CFRange(location: 3, length: length ?? passage.utf16.count)
                let range = AXValueCreate(.cfRange, &span)!
                return Selection.readField(attribute: { key in
                    if key as String == "AXSubrole" { return secure ? "AXSecureTextField" as NSString : nil }
                    reads += 1
                    if key as String == "AXSelectedText" { return direct as NSString? }
                    if key as String == "AXSelectedTextRange" { return range }
                    return nil
                }, parameterized: { key, value in
                    ranges += 1
                    guard key as String == "AXStringForRange", CFEqual(value, range) else { return nil }
                    return passage as NSString
                })
            }
            check("secure fields are never queried for text", field("secret", secure: true) == nil && reads == 0)
            check("direct selection wins", field("direct") == "direct" && ranges == 0)
            check("empty and excessive ranges are never read", field(length: 0) == nil && field(length: Clip.limit * 4 + 1) == nil && ranges == 0)
            check("incomplete range rejected", field(length: passage.utf16.count + 1) == nil)
            check("blank direct text falls back to a UTF-16 range", field("  ") == passage)

            let model = Model()
            var requests: [[String: Any]] = []
            model.testSend = { if $0["type"] as? String == "user" { requests.append($0) } }
            model.selectionAllowed = { true }
            model.reportedSelection = { field() }; model.selectionBlocked = { nil }
            model.readClipboard = { check("unexpected clipboard access", false); return .empty }
            model.holdToTalk(true)
            model.holdToTalk(false)
            check("release before audio is ready clears the selection", requests.isEmpty && model.clip == nil && !model.holding)
            model.ears.openForTest()
            model.holdToTalk(true)
            model.take("translate", now: Date())
            model.holdCancelled()
            model.holdToTalk(false)
            check("a cancelled Fn shortcut sends nothing", requests.isEmpty && !model.ears.capturing && model.clip == nil)
            model.ears.secondOpinion = { true }
            model.ears.takeAudio = { _ in Data([1]) }
            model.ears.understand = { _ in "translate this into Ukrainian" }
            var gesture = FnGesture()
            for tick in 0...20 {
                let event = gesture.feed(time: 10 + Double(tick) / 20, fnDown: tick < 20,
                                         spaceDown: false, othersDown: false, lastOther: 0)
                if event == .holdStarted {
                    model.holdToTalk(true)
                    model.reportedSelection = { "different selection" }
                    model.take("translate", now: Date())
                }
                if event == .holdEnded { model.holdToTalk(false) }
            }
            check("release waits for final transcription", requests.isEmpty && model.ears.transcribing)
            let deadline = Date().addingTimeInterval(5)
            while requests.isEmpty && Date() < deadline { try? await Task.sleep(for: .milliseconds(10)) }
            let request = requests.first ?? [:]
            let text = request["text"] as? String ?? ""
            check("one private Fn request", requests.count == 1 && request["private"] as? Bool == true && request["overheard"] as? Bool == false)
            check("final transcript and original selection travel together", text.hasPrefix("translate this into Ukrainian") &&
                  text.contains(TextAction.dataBlock(passage)) && !text.contains("different selection"))
            print("failures:", wrong)
            exit(wrong == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }
}
