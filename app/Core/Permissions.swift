// What macOS must allow for everything to work, in one list: shown at the top of Settings while any is missing,
// and Settings opens by itself at the first start. Each is asked for only when its button is clicked.
import AppKit
import AVFoundation
import EventKit
import Speech

enum Permission: String, CaseIterable {
    case microphone, speech, accessibility, screen, calendar

    var name: String {
        switch self {
        case .microphone: return Language.pick("Microphone", "Мікрофон")
        case .speech: return Language.pick("Speech Recognition", "Розпізнавання мовлення")
        case .accessibility: return Language.pick("Accessibility", "Універсальний доступ")
        case .screen: return Language.pick("Screen Recording", "Запис екрана")
        case .calendar: return Language.pick("Calendar and Reminders", "Календар і Нагадування")
        }
    }
    var why: String {
        switch self {
        case .microphone: return Language.pick("To hear you.", "Щоб чути вас.")
        case .speech: return Language.pick("To turn what you say into text on this Mac, and to hear its name.", "Щоб перетворювати сказане на текст на цьому Mac і чути своє ім'я.")
        case .accessibility: return Language.pick("The selected text when you say \"this\", Esc during a look, pointing at things.", "Виділений текст, коли кажете «це», Esc під час погляду, вказування на речі.")
        case .screen: return Language.pick("Looking at the screen when you ask, hide and seek behind lines. After allowing it, quit and open the app again.", "Погляд на екран, коли просите, хованки за лініями. Після дозволу закрийте й відкрийте програму знову.")
        case .calendar: return Language.pick("Meetings and reminders when they are due.", "Зустрічі й нагадування вчасно.")
        }
    }
    // For a test: what each check says, instead of asking macOS.
    nonisolated(unsafe) static var testing: [Permission: Bool]?

    @MainActor var granted: Bool {
        if let testing = Self.testing { return testing[self] ?? false }
        switch self {
        case .microphone: return AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        // Missing only when refused: macOS's newer speech engine may never ask, and then nothing needs allowing.
        case .speech: return SFSpeechRecognizer.authorizationStatus() != .denied
        case .accessibility: return Selection.allowed()
        case .screen: return ScreenLook.allowed
        case .calendar: return MacTools.hasAccess(.event) && MacTools.hasAccess(.reminder)
        }
    }
    @MainActor static var missing: [Permission] { allCases.filter { !$0.granted } }
    // Whether this start is the first, with something missing: then Settings opens on the list. Once only.
    @MainActor static func firstStart(_ store: UserDefaults = .standard) -> Bool {
        guard !store.bool(forKey: "permissionsShown") else { return false }
        store.set(true, forKey: "permissionsShown")
        return !missing.isEmpty
    }

    // macOS's own question where it still can ask, else its settings pane: a refusal can only be undone there.
    @MainActor func ask() async {
        let pane: String
        switch self {
        case .microphone:
            if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined { _ = await AVCaptureDevice.requestAccess(for: .audio); return }
            pane = "Privacy_Microphone"
        case .speech:
            if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
                await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in SFSpeechRecognizer.requestAuthorization { @Sendable _ in done.resume() } }
                return
            }
            pane = "Privacy_SpeechRecognition"
        case .accessibility:
            _ = Selection.allowed(askingMacOS: true); return       // macOS shows its own prompt, with a button to its settings
        case .screen:
            if ScreenLook.ask() { return }
            pane = "Privacy_ScreenCapture"
        case .calendar:
            await MacTools().askForAccess()
            if granted { return }
            pane = "Privacy_Calendars"
        }
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
    }
}
