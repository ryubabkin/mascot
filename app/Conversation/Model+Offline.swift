import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // MARK: No connection, and starting at login
    // Without a connection a request is on hold: it says so, and sends the request
    // when the connection is back within a couple of minutes. The local model is never offered: the user may have none, and
    // switches to it in Settings when they want it.
    static let holdFor = 120.0
    func onHold(_ reason: String, request: String?, counted: Bool = false) {
        speaker.stop(); clearAnswer()
        if let request, !online { heldRequest = (request, Date().addingTimeInterval(Self.holdFor), counted) }
        let line = request != nil && !online ? Language.pick("\(reason) I'll ask as soon as the connection is back.", "Немає зв'язку з Claude. Спитаю, щойно зв'язок повернеться.")
                                              : Language.pick("\(reason) Try again in a moment.", "Claude не відповідає. Спробуйте за хвилину.")
        text = line; resultShownUntil = Date().addingTimeInterval(10)
        speaker.say(line)
    }
    // Back online with a request on hold: it goes now; one held too long is dropped.
    func sendHeld(now: Date) {
        guard let held = heldRequest else { return }
        if now > held.until { heldRequest = nil; return }
        // Only at a quiet moment: never over a line being typed, words being said, a game or a card.
        guard online, !busy, !typing, !ears.capturing, !transcribing, hiding == nil, chase == nil, approvals.isEmpty, questions.isEmpty else { return }
        heldRequest = nil; deliverRequest(held.text, canHold: false, counted: held.counted, resent: true)
    }
    // "Who is ...?" answered straight from Wikipedia, without the model.
    var startsAtLogin: Bool { SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval }
    func setStartsAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginNote = SMAppService.mainApp.status == .requiresApproval ? "Approve it in System Settings > General > Login Items." : ""
        } catch { loginNote = "macOS refused: \(error.localizedDescription)" }
        objectWillChange.send()
    }
}
