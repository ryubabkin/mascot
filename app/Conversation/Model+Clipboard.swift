import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // MARK: Clipboard, dropped files and screenshots
    // Shows what's on the clipboard with buttons. A copied picture becomes an attachment.
    func openClipboard() {
        guard !busy else { return }
        stopHiding(); endChase(); speaker.stop(); typing = false
        clearAnswer(); unread = false; screenshot = nil; copied = false; clipSelected = false
        switch readClipboard() {
        case .text(let found):
            if found.count > Clip.limit { clipboardProblem(Language.pick("The copied text is too long for me (over 20,000 characters).", "Скопійований текст задовгий (понад 20 000 символів).")) }
            else { clip = found }
        case .picture(let png):
            clip = nil
            do { attachments = [try Clip.save(png, in: pictureFolder)] } catch { fail(error.localizedDescription) }
        case .secret: clipboardProblem(Language.pick("That was copied as private, like a password, so I leave it alone.", "Це скопійовано як приватне, наприклад пароль, тому я це не чіпаю."))
        case .empty: clipboardProblem(Language.pick("The clipboard is empty. Copy some text or a picture first.", "Буфер порожній. Спершу скопіюйте текст або зображення."))
        }
    }
    func clipboardProblem(_ line: String) {
        clip = nil
        text = line; resultShownUntil = Date().addingTimeInterval(10); speaker.say(line)
    }
    // An action on the clipboard: on the text already shown, or read now.
    func useClipboard(_ action: TextAction, target: String? = nil) {
        guard !busy else { return }
        if clip == nil { openClipboard() }
        if let found = clip {
            awake = true; awakeUntil = Date().addingTimeInterval(followUp)
            let selected = clipSelected
            send(action, target: target, on: found)
            if busy { usedSource = Self.describe(selected ? .selection : .clipboard, characters: found.count) }
        } else if !attachments.isEmpty {
            useFiles(action, target: target)
        }
    }
    // A button under dropped files or a screenshot.
    func useFiles(_ action: TextAction, target: String? = nil) {
        guard !busy, !attachments.isEmpty else { return }
        awake = true; awakeUntil = Date().addingTimeInterval(followUp)
        deliverRequest(action.request(forFiles: attachments.count, target: target), canHold: false)
        guard busy else { return }
        silentTurn = action == .translate
        translating = action == .translate
    }
    // The selection or copied text is what shows (Bubble.swift: nothing above it).
    var clipShown: Bool { clip != nil && approvals.isEmpty && questions.isEmpty && !needsSpeechModel && notices.isEmpty && !(report != nil && reportOpen && !busy) }
    // A typed instruction under copied text.
    func sendTypedAboutClip() {
        let wanted = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, !wanted.isEmpty, clip != nil else { return }
        quiet = true; typed = ""
        typing = false
        askAboutClip(wanted)
    }
    // An instruction, typed or spoken, while the selection or copied text is shown: it is about that text, as a
    // button would be (otherwise "translate" said under a shown selection didn't see it). A note is the
    // note shortcut, not a question about the text. False when no text is shown.
    @discardableResult func askAboutClip(_ wanted: String) -> Bool {
        guard !busy, let found = clip else { return false }
        if VoiceNote.parse(wanted) != nil {
            clip = nil; clipSelected = false; input = wanted; submit(); return true
        }
        ask(wanted, about: found, source: clipSelected ? .selection : .clipboard)
        return true
    }
    func finishTextWork() {
        let result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var aloud: String?
        if let change = copyBack, !result.isEmpty {
            // Something else copied in the meantime is not overwritten: the Copy button is there instead.
            if clipboardCount() == change {
                writeClipboard(result); copied = true
                aloud = Language.pick("Done. It's on your clipboard.", "Готово. Результат у буфері.")
            } else {
                aloud = Language.pick("Done. You copied something else meanwhile, so the result is only on screen.", "Готово. Ви вже скопіювали інше, тож результат лише на екрані.")
            }
        } else if silentTurn && !result.isEmpty {
            aloud = Language.pick("Done. It's on screen.", "Готово. Результат на екрані.")
        }
        // A short translation is what you want to hear.
        if translating && !result.isEmpty && result.count <= Self.spokenTranslation { onAlert?("translation: " + result); speaker.sayInItsLanguage(result) }
        else if let aloud { onAlert?(aloud); speaker.say(aloud) }
        copyBack = nil; translating = false
    }
    // When called, show what is selected, so it's clear what "this" will mean. Nothing is sent.
    func showSelection() {
        guard !busy else { return }
        replaceTarget = nil; offeredReplacement = nil      // a new call: only its own selection may be replaced
        // A new call must never reuse a previous selection when the current read fails.
        if clipSelected { clip = nil; clipSelected = false }
        guard attachments.isEmpty, UserDefaults.standard.bool(forKey: "selectedText") else { return }
        selectionCall += 1; selectionUnread = nil
        guard selectionAllowed() else { record(["event": "selection", "outcome": "no accessibility"]); return }
        if let found = reportedSelection() { showSelected(found); return }
        // An Electron app that was just asked for its accessibility builds it in a moment: read again while the user speaks.
        guard wakeSelection() else { return }
        let call = selectionCall
        Task { @MainActor in
            for _ in 0..<8 {
                try? await Task.sleep(for: .milliseconds(100))
                guard call == selectionCall, awake, !busy, clip == nil, attachments.isEmpty else { return }
                if let found = reportedSelection() { showSelected(found, how: "after asking the app"); return }
            }
        }
    }
    private func showSelected(_ found: String, how: String = "reported") {
        guard found.count <= Clip.limit else {
            // Never cut short, never taken for nothing selected (CORE-130): said on screen, and told to the conversation.
            record(["event": "selection", "outcome": "too long"])
            selectionUnread = "too long: \(found.count) characters, over the \(Clip.limit) Buddy can take"
            if text.isEmpty || !unread { text = Language.pick("The selected text is too long for me (over \(Clip.limit) characters). Select a shorter passage.",
                                 "Виділений текст задовгий (понад \(Clip.limit) символів). Виділіть коротший уривок.")
                resultShownUntil = Date().addingTimeInterval(10) }
            return
        }
        record(["event": "selection", "outcome": "preview", "how": how])
        clip = found; clipSelected = true; screenshot = nil
        replaceTarget = selectionTarget().flatMap { $0.text == found ? $0 : nil }
        clearAnswer()
    }
    static func describe(_ source: Source, characters: Int = 0) -> String {
        switch source {
        case .selection: return Language.pick("Using the selected text (\(characters) characters)", "Беру виділений текст (символів: \(characters))")
        case .clipboard: return Language.pick("Using the copied text (\(characters) characters)", "Беру скопійований текст (символів: \(characters))")
        }
    }
    func ask(_ question: String, about found: String, source: Source = .clipboard) {
        guard !busy else { return }
        defer { if busy { usedSource = Self.describe(source, characters: found.count) } }
        if found.count > Clip.limit { clipboardProblem(Language.pick("That's too long for me (over 20,000 characters).", "Це задовгий текст (понад 20 000 символів).")); return }
        awake = true; awakeUntil = Date().addingTimeInterval(followUp)
        let instruction = "Use the supplied text for this request. For translation, give the complete translation, preserving line breaks. Use the requested target language. If none is specified, translate Ukrainian into English and other languages into Ukrainian. For other tasks answer in the reply language unless asked otherwise."
        deliverRequest(question + "\n" + instruction + "\n" + TextAction.dataBlock(found), canHold: false)
    }
    func send(_ action: TextAction, target: String?, on found: String) {
        if action == .grammar { proofread(found); return }
        let change = clipboardCount()
        deliverRequest(action.request(forText: found, target: target), canHold: false)
        guard busy else { return }
        copyBack = action.rewrites ? change : nil
        silentTurn = action.rewrites
        translating = action == .translate
    }
    // While it is attending (called, not working, not hearing), a new selection is told as an event: its size and app only.
    // Looked at every few seconds, only with "selection" allowed in Settings.
    func watchSelection(now: Date) {
        // Not attending, a selection is news only if the judge is on and thinks it worth waking for.
        let judged = !awake && UserDefaults.standard.bool(forKey: "judge")
        // Called or left: what is selected at that moment is the new baseline, no news.
        if awake != selectionWhileAwake { selectionWhileAwake = awake; selectionSeen = -1; selectionReading = -1 }
        if let asked = wakeAsked, now.timeIntervalSince(asked.at) > 10 { wakeAsked = nil }      // no answer came (the helper was down): ask again next time
        guard awake || judged else { selectionSeen = -1; selectionReading = -1; return }
        guard !busy, eventTurn == nil, !ears.capturing, !transcribing, now.timeIntervalSince(selectionLooked) >= 2, UserDefaults.standard.bool(forKey: "selectedText"), selectionAllowed() else { return }
        selectionLooked = now
        let n = reportedSelection()?.count ?? 0, before = selectionReading
        selectionReading = n
        if selectionSeen < 0 { selectionSeen = n; return }        // what was selected when it was called is no news
        guard n > 0, n == before, n != selectionSeen else { return }      // two equal readings: not still being dragged
        selectionSeen = n
        let name = frontApp()
        if awake { notice("selection", "The user selected text\(name.isEmpty ? "" : " in \(name)"), about \(n) characters. You have not read it.", now: now); return }
        // Not attending: something unasked, so not while it may not go unasked; and one question at a time.
        guard wakeAsked == nil, unaskedHold(now: now) == nil else { return }
        wakeIds += 1; wakeAsked = (wakeIds, n, name, now)
        send(["type": "wake_judge", "id": wakeIds, "kind": "selection", "app": name, "size": n])
    }
    // The judge's answer: worth waking for, it is an event as one made while attending, saying it wasn't.
    func wakeJudged(id: Int, wake: Bool, now: Date = Date()) {
        guard let asked = wakeAsked, asked.id == id else { return }
        wakeAsked = nil
        // Recheck the context at delivery without reading the selection again.
        guard wake, !awake, !busy, eventTurn == nil, !ears.capturing, !transcribing,
              now.timeIntervalSince(asked.at) <= 10, selectionReading == asked.size,
              UserDefaults.standard.bool(forKey: "judge"), UserDefaults.standard.bool(forKey: "selectedText"),
              selectionAllowed(), frontApp() == asked.app, mayGoUnasked(now: now) else { return }      // unasked: it counts for the day
        notice("selection", "While you were not attending, the user selected text\(asked.app.isEmpty ? "" : " in \(asked.app)"), about \(asked.size) characters. You have not read it.", now: now)
    }
    func dismissScreenshot() { screenshot = nil; recentShot = nil }
    // Called a few times a second. Looks at the screenshot folder only when the user switched that on.
    func watchScreenshots(now: Date) {
        if screenshot != nil && (awake || ears.capturing) { screenshotUntil = max(screenshotUntil, now.addingTimeInterval(10)) }   // you're about to ask
        if screenshot != nil && now > screenshotUntil { screenshot = nil }
        guard UserDefaults.standard.bool(forKey: "screenshotOffers") else { screenshots = nil; return }
        if screenshots == nil { screenshots = ScreenshotWatch(folder: screenshotFolder, since: now); return }
        guard now.timeIntervalSince(lastLook) >= 1, !busy, !holdingAlerts, hiding == nil, chase == nil, attachments.isEmpty, clip == nil, leftAt == nil else { return }
        lastLook = now
        if let path = screenshots?.newOne() { screenshot = path; screenshotUntil = now.addingTimeInterval(30); recentShot = path; recentShotUntil = now.addingTimeInterval(90); shotSeen = now; pastime = nil; notice("screenshot", "The user just took a screenshot. You have not seen it.", now: now) }
    }
    func takeScreenshot() {
        guard let path = screenshot else { return }
        screenshot = nil; recentShot = nil
        if !busy { clearAnswer(); unread = false }
        attachments = [path]
    }

    // Put a result in place of the selection it came from (the Replace button, or asked by voice): only where the
    // same text is still selected, never through the clipboard. False with why when it was left as it was.
    @discardableResult func replaceSelection(with new: String) -> (ok: Bool, why: String) {
        guard let target = replaceTarget else {
            replaceNote = Language.pick("There is nothing to replace any more: select the text and call me again.", "Замінювати вже нічого: виділіть текст і покличте мене знову.")
            return (false, "There is no selection from this call to replace.")
        }
        // The result stays on screen whatever happens; only a note under it says how it went.
        if let refusal = replaceInApp(target, new) {
            record(["event": "replace", "outcome": refusal == .unconfirmed ? "unconfirmed" : "left"])
            if refusal == .unconfirmed { replaceTarget = nil; offeredReplacement = nil }      // perhaps done: never twice
            replaceNote = refusal.forUser
            return (false, refusal.why)
        }
        record(["event": "replace", "outcome": "done"])
        replaceTarget = nil; offeredReplacement = nil
        replaceNote = Language.pick("Replaced in the app.", "Замінено в застосунку.")
        return (true, "Replaced.")
    }
}
