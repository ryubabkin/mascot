import AppKit
import ApplicationServices

// A text field in another app, as Accessibility shows it: what is selected, whether it takes a change, and whether
// it really changes when told to.
@MainActor final class FakeField {
    var text: String, selected = true, settable = true, obeys = true, password = false, sets = 0, location = 0
    init(_ text: String) { self.text = text }
    var field: Selection.Field {
        Selection.Field(attribute: { [self] key in
            switch key as String {
            case "AXSubrole": return password ? "AXSecureTextField" as NSString : nil
            case "AXSelectedText": return selected ? text as NSString : nil
            case "AXSelectedTextRange": var span = CFRange(location: location, length: selected ? text.utf16.count : 0); return AXValueCreate(.cfRange, &span)
            default: return nil
            }
        }, parameterized: { [self] _, _ in text as NSString },
           settable: { [self] _ in settable },
           set: { [self] _, value in sets += 1; if obeys, let new = value as? String { text = new }; return true })
    }
}

extension SelfTests {
    static func selection(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-selection" else { return }
        Task { @MainActor in
            UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en",
                "judge": false, "debug": false], forName: UserDefaults.argumentDomain)
            var wrong = 0
            func check(_ name: String, _ ok: Bool) {
                print(ok ? "PASS" : "FAIL", name)
                if !ok { wrong += 1 }
            }
            let passage = "Kyiv 🌻\nSecond line."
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
            let helper = NodeHelper(script: "test/selection-fixture.mjs", dirKey: "CABridgeDir",
                                    dirVariable: "CA_BRIDGE_DIR", logName: "selection-fixture.log")
            var completed = false, wrote = false
            helper.onMessage = { message in
                model.receive(message)
                if message["type"] as? String == "done" { completed = message["ok"] as? Bool == true }
            }
            do { try helper.start() }
            catch { print("FAIL starting the selection fixture", error); exit(1) }
            model.testSend = { message in
                guard message["type"] as? String == "user" else { return }
                requests.append(message)
                helper.send(message)
            }
            model.writeClipboard = { _ in wrote = true }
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
            let deadline = Date().addingTimeInterval(10)
            while !completed && helper.running && Date() < deadline { try? await Task.sleep(for: .milliseconds(10)) }
            let request = requests.first ?? [:]
            let text = request["text"] as? String ?? ""
            check("one private Fn request", requests.count == 1 && request["private"] as? Bool == true && request["overheard"] as? Bool == false)
            check("final transcript and original selection travel together", text.hasPrefix("translate this into Ukrainian") &&
                  text.contains(TextAction.dataBlock(passage)) && !text.contains("different selection"))
            check("TOOL-001 TOOL-002 both streamed lines reach the displayed answer", completed && !model.busy
                  && model.text == "Київ 🌻\nДругий рядок.")
            check("TOOL-008 the answer identifies the selection", model.usedSource == "Using the selected text (\(passage.count) characters)")
            check("TOOL-141 asking for translation alone leaves the clipboard alone", !wrote)

            // The same request in an Electron app: it reports no selection until asked for its accessibility, then does.
            completed = false
            var woken = 0, wokenAtRead = false
            model.wakeSelection = { woken += 1; wokenAtRead = true; return true }
            model.reportedSelection = { if wokenAtRead { return passage }; return nil }
            model.ears.openForTest()
            model.holdToTalk(true)
            for _ in 0..<200 where model.clip == nil { try? await Task.sleep(for: .milliseconds(10)) }
            model.take("translate", now: Date())
            model.holdToTalk(false)
            let wakeDeadline = Date().addingTimeInterval(10)
            while !completed && helper.running && Date() < wakeDeadline { try? await Task.sleep(for: .milliseconds(10)) }
            let wokenText = requests.count == 2 ? requests[1]["text"] as? String ?? "" : ""
            check("TOOL-001 in an Electron app the app is asked for its accessibility once, and the selection then goes with the spoken request",
                  woken == 1 && completed && wokenText.contains(TextAction.dataBlock(passage)) && model.usedSource == "Using the selected text (\(passage.count) characters)")
            // Read where it worked at once: nothing is asked of the app.
            woken = 0
            model.reportedSelection = { passage }
            model.showSelection()
            check("TOOL-001 an app that reports its selection is never asked for more", woken == 0 && model.clip == passage)
            // A late reading never lands after the call ended.
            wokenAtRead = false
            model.reportedSelection = { wokenAtRead ? passage : nil }
            model.wakeSelection = { Task { @MainActor in try? await Task.sleep(for: .milliseconds(150)); wokenAtRead = true }; return true }
            model.clip = nil; model.clipSelected = false
            model.showSelection()
            model.sleep()
            try? await Task.sleep(for: .milliseconds(1000))
            check("TOOL-001 a selection read after the call ended is not shown", model.clip == nil)
            helper.stop()

            // CORE-130: a selection that can't be used is said, never cut short or taken for nothing selected.
            model.reportedSelection = { String(repeating: "a", count: Clip.limit + 1) }
            model.awake = true
            model.showSelection()
            check("CORE-130 a selection over the limit is not cut short: the user is told, and so is the conversation",
                  model.clip == nil && model.text.contains("too long") && (model.status(now: Date())["selection"] ?? "").contains("too long"))
            model.testSend = { message in if message["type"] as? String == "user" { requests.append(message) } }
            model.deliverRequest("what does it say", canHold: false)
            let toldWith = (requests.last?["status"] as? [String: String])?["selection"] ?? ""
            model.stop(now: true)
            check("CORE-130 the too-long note goes with that call's request only, not with later ones",
                  toldWith.contains("too long") && (model.status(now: Date())["selection"] ?? "").isEmpty)
            // TOOL-141: a result in place of the selection, only where it is safe, never through the clipboard.
            @MainActor func replaced(_ setUp: (FakeField) -> Void) -> (FakeField, Selection.Refusal?) {
                let f = FakeField("Kyiv"); setUp(f)
                return (f, Selection.replace(Selection.Target(field: f.field, text: "Kyiv", location: 0), with: "Київ"))
            }
            let (plain, plainWhy) = replaced { _ in }
            check("TOOL-141 the same text still selected in an editable field is replaced", plainWhy == nil && plain.text == "Київ")
            let (moved, movedWhy) = replaced { $0.text = "Kyiv, edited" }
            check("TOOL-141 a selection changed since it was read is left untouched, with why", moved.sets == 0 && moved.text == "Kyiv, edited" && movedWhy == .changed)
            let (gone, _) = replaced { $0.selected = false }
            check("TOOL-141 nothing selected there any more: left untouched", gone.sets == 0)
            let (readOnly, readOnlyWhy) = replaced { $0.settable = false }
            check("TOOL-141 a read-only field is left untouched, with why", readOnly.sets == 0 && readOnlyWhy == .readOnly)
            let (secret, _) = replaced { $0.password = true }
            check("TOOL-141 a password field is never written", secret.sets == 0)
            let (deaf, deafWhy) = replaced { $0.obeys = false }
            check("TOOL-141 an app that says yes but shows no change is reported as unconfirmed, not taken as done", deafWhy == .unconfirmed)
            let (elsewhere, elsewhereWhy) = replaced { $0.location = 12 }
            check("TOOL-141 the same words selected elsewhere (another place, tab or document) are not replaced", elsewhere.sets == 0 && elsewhereWhy == .changed)

            // Through the app: offered with a button, replaced on a click, or at once when asked by voice.
            let editor = FakeField(passage)
            model.selectionTarget = { Selection.Target(field: editor.field, text: passage) }
            model.reportedSelection = { passage }
            model.awake = true; model.text = ""
            model.showSelection()
            var results: [[String: Any]] = []
            model.testSend = { message in
                if message["type"] as? String == "user" { requests.append(message) }
                if message["type"] as? String == "app_result" { results.append(message) }
            }
            model.deliverRequest("translate this into Ukrainian", canHold: false)
            model.receive(["type": "app_tool", "id": 41, "name": "replace_selection", "args": ["text": "Київ 🌻\nДругий рядок.", "offer": true]])
            let offered = model.offeredReplacement
            model.stop(now: true)
            check("TOOL-141 an offer changes nothing until the click, and shows a Replace button",
                  results.last?["ok"] as? Bool == true && offered == "Київ 🌻\nДругий рядок." && editor.sets == 0)
            model.offeredReplacement = offered
            let clicked = model.replaceSelection(with: offered ?? "")
            check("TOOL-141 the click replaces the selection in the app, leaves the clipboard alone and removes the button",
                  clicked.ok && editor.text == "Київ 🌻\nДругий рядок." && !wrote && model.offeredReplacement == nil)
            let again = model.replaceSelection(with: "twice")
            check("TOOL-141 one selection is replaced once", !again.ok && editor.text == "Київ 🌻\nДругий рядок.")
            // A replace that can't be done keeps the result on screen and says why under it.
            let stubborn = FakeField(passage); stubborn.settable = false
            model.selectionTarget = { Selection.Target(field: stubborn.field, text: passage) }
            model.showSelection()
            model.text = "Київ 🌻"
            let refused = model.replaceSelection(with: "Київ 🌻")
            check("TOOL-141 a refused replace leaves the document and the result as they were, and says why",
                  !refused.ok && stubborn.sets == 0 && model.text == "Київ 🌻" && model.replaceNote != nil)
            model.offeredReplacement = "x"; model.clearAnswer()
            check("TOOL-141 the Replace button goes with its answer", model.offeredReplacement == nil && model.replaceNote == nil)
            // Words perhaps not meant for it: only offered, never replaced at once.
            let overheard = FakeField(passage)
            model.selectionTarget = { Selection.Target(field: overheard.field, text: passage) }
            model.showSelection()
            model.deliverRequest("put it in place", canHold: false)
            model.overheardTurn = true
            model.receive(["type": "app_tool", "id": 44, "name": "replace_selection", "args": ["text": "Київ"]])
            let overheardOffer = model.offeredReplacement
            model.stop(now: true); model.overheardTurn = false
            check("TOOL-141 TOOL-124 overheard words only offer a replace; the document is untouched", overheard.sets == 0 && overheardOffer == "Київ")
            let spoken = FakeField(passage)
            model.selectionTarget = { Selection.Target(field: spoken.field, text: passage) }
            model.showSelection()
            model.deliverRequest("translate this and put it in place", canHold: false)
            model.receive(["type": "app_tool", "id": 42, "name": "replace_selection", "args": ["text": "Київ"]])
            model.stop(now: true)
            check("TOOL-141 asked by voice, it is replaced at once", results.last?["ok"] as? Bool == true && spoken.text == "Київ")
            // In a conversation that read a web page (or was told news), the user's own words still replace at once.
            let afterPage = FakeField(passage)
            model.selectionTarget = { Selection.Target(field: afterPage.field, text: passage) }
            model.showSelection()
            model.readPage = true
            model.deliverRequest("translate this and put it in place", canHold: false)
            model.receive(["type": "app_tool", "id": 45, "name": "replace_selection", "args": ["text": "Київ"]])
            model.stop(now: true); model.readPage = false
            check("TOOL-141 asked by voice after a page was read in the conversation, it is still replaced at once", afterPage.text == "Київ")
            let untouched = FakeField(passage)
            model.selectionTarget = { Selection.Target(field: untouched.field, text: passage) }
            model.showSelection()
            model.reportedSelection = { nil }
            model.showSelection()
            model.deliverRequest("put it in place", canHold: false)
            model.receive(["type": "app_tool", "id": 43, "name": "replace_selection", "args": ["text": "Київ"]])
            model.stop(now: true)
            check("TOOL-141 a new call with nothing selected forgets the earlier selection: nothing is replaced", results.last?["ok"] as? Bool == false && untouched.sets == 0)

            let sentBefore = requests.count
            model.selectionAllowed = { false }
            model.reportedSelection = { check("revoked selection access is never read", false); return passage }
            model.testSend = { message in
                if message["type"] as? String == "user" { requests.append(message) }
            }
            model.ears.openForTest()
            model.holdToTalk(true)
            model.take("translate", now: Date())
            model.holdToTalk(false)
            let nextDeadline = Date() + 3
            while model.ears.transcribing && Date() < nextDeadline { try? await Task.sleep(for: .milliseconds(10)) }
            check("TOOL-001 a second Fn request never reuses the earlier selection after access is revoked",
                  model.clip == nil && !model.ears.transcribing && requests.count == sentBefore + 1 &&
                  requests.dropFirst(sentBefore).allSatisfy { request in
                      let text = request["text"] as? String ?? ""
                      return !text.contains(passage) && !text.contains(TextAction.dataMarker)
                  })
            print("failures:", wrong)
            exit(wrong == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }
}
