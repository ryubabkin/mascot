import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // MARK: Ears: voice only ever submits a question; approving still takes a click
    // Called: the helper opens (or renews) the Claude session while the request is still being said,
    // so its start-up isn't part of the wait for the answer. Nothing is sent to the model.
    func warmSession() {
        guard engine == "cloud", online, !busy else { return }
        warmed += 1
        if testSend == nil { try? connect(); send(["type": "warm", "projects": BuilderFolders.all]) }
    }
    func setWake(_ on: Bool) {
        wakeEnabled = on
        UserDefaults.standard.set(on, forKey: "wake")
        ears.endCapture(); input = ""; awake = false
        if ears.isOpen { ears.reopen() } else { ears.refresh() }     // with or without the English wake listener
    }
    // The microphone is open only during a conversation, or all the time if the user chose
    // "always listen"; and never while the assistant works or talks.
    var micWanted: Bool { !typing && !transcribing && ((wakeEnabled && !inCallNow) || (inConversation && !quiet && (wakeEnabled || calledNow))) && !busy && !speaking && !needsSpeechModel && chase == nil && micTrouble == nil }
    var isAnswering: Bool { busy || speaking }
    var wantsWakeEar: Bool { wakeEnabled }
    func take(_ transcript: String, now: Date) { ears.take(transcript, now: now) }
    func takeWake(_ transcript: String, now: Date) { ears.takeWake(transcript, now: now) }
    func earsWoke(now: Date) { clearAnswer(); wake(now: now); calledNow = true }
    func earsWereAddressed() { quiet = false; speaker.muted = false; calledNow = true }
    func earsShow(_ words: String) { input = words }
    func earsCapturing(_ on: Bool) { listening = on }
    func earsTranscribing(_ on: Bool) { transcribing = on }
    func earsHeard(_ words: String, now: Date, voiceEnd: TimeInterval?) { accept(words, now: now, voiceEnd: voiceEnd) }
    func earsNeedSpeechModel() { needsSpeechModel = true }
    func earsTook(whisper milliseconds: Int) { record(["event": "whisper", "ms": milliseconds]) }
    func earsDropped(_ why: String) { record(["event": "heard", "outcome": why]) }
    func earsUncertain(_ draft: String, now: Date) {
        // The proposed text stays local. It must not reach a shortcut, a tool
        // or the conversation without the user reviewing it.
        input = ""; calledNow = false
        guard !busy, !typing, !presenting, !sharedHolds, !inCallNow, !draft.isEmpty,
              approvals.isEmpty, questions.isEmpty, attachments.isEmpty, clip == nil, screenshot == nil else {
            ears.refresh(); return
        }
        awake = true; quiet = true; typing = true
        typed = draft; speechDraft = draft
        text = Language.pick("Uncertain transcription. Edit or repeat.", "Невпевнене розпізнавання. Виправте або повторіть.")
        awakeUntil = now.addingTimeInterval(Self.typingTime)
        ears.refresh()
    }

    func earsOpened() {
        if chimeWhenReady { chime(); awakeUntil = Date().addingTimeInterval(max(followUp, 10)) }
    }
    func earsFailed(_ message: String, repeated: Bool) {
        // Waits and tries again (sooner if called or after the Mac wakes); "always listen" stays on.
        let called = awake
        micTrouble = Date()
        if repeated { sleep() } else { awake = false }
        EarsLog.note("waiting \(Int(Self.micRetry)) s before trying again")
        // Only someone who called it needs to be told; microphone trouble never ends a running request.
        if called && !busy { fail(message) }
    }
    // Back to waiting for the wake phrase. The cloud closes with the conversation.
    func sleep() {
        awake = false; heldTurn = false; calledNow = false; ears.endCapture(); input = ""
        if typing { typing = false; typed = "" }
        ears.forget()
        quiet = false; speaker.muted = false
        if !unread { clearAnswer() }
        if clipSelected { clip = nil; clipSelected = false }     // an old selection isn't kept around
        ears.reopen()
    }
    func accept(_ said: String, now: Date, voiceEnd: TimeInterval? = nil) {
        if WakePhrase.isStop(said) {
            heldRequest = nil       // a request on hold is called off too
            record(["event": "heard", "outcome": "stop"])
            if testDeliver == nil { NSSound(named: "Pop")?.play() }
            if busy { stop() }
            sleep()
            return
        }
        if said.isEmpty { input = ""; record(["event": "heard", "outcome": "nothing"]) }
        else {
            if busy && testDeliver == nil { record(["event": "heard", "outcome": "busy"]) }      // submit() takes nothing while it works
            untilBeforeHeard = awakeUntil; awakeUntil = now.addingTimeInterval(followUp)
            overheardNext = !calledNow; calledNow = false
            if let testDeliver { input = ""; testDeliver(said) } else { input = said; submit(voiceEnd: voiceEnd) }
            overheardNext = false          // taken by the request, or answered here without one
        }
        ears.refresh()
    }
    // One recogniser listens to one language, so changing it reopens the microphone.
    func setLanguage(_ code: String) {
        guard code != Language.code else { return }
        UserDefaults.standard.set(code, forKey: "language")
        speaker.languageChanged()
        ears.endCapture(); input = ""; needsSpeechModel = false
        objectWillChange.send()
        ears.reopen()
    }
    func downloadSpeechModel() {
        guard !downloading else { return }
        downloading = true
        Task {
            do {
                try await Listener.downloadModel()
                needsSpeechModel = false
                text = Language.pick("All set. Hold \(CallKey.chosen.name) and talk, or double-click me.", "Готово. Утримуйте \(CallKey.chosen.name) і говоріть або двічі клацніть мене."); awake = true; awakeUntil = Date().addingTimeInterval(followUp)
            } catch { needsSpeechModel = false; fail(error.localizedDescription) }
            downloading = false
        }
    }
}
