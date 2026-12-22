// "My YouTube subscriptions" in the Add… form (FollowSheet.swift): the account, the key, and what the first reading
// would change. Only the click on Follow them keeps the key and changes anything.
import SwiftUI

@MainActor final class YouTubeForm: ObservableObject {
    @Published var handle = ""
    @Published var key = ""
    @Published var working = false
    @Published var keyRefused = false     // by the Keychain
    @Published var found: Model.YouTubeFound?
    @Published var problem: YouTube.Problem?
    private var asked = 0       // a Cancel during the reading: its answer is dropped

    func clear() { asked += 1; handle = ""; key = ""; found = nil; problem = nil; working = false; keyRefused = false }
    func find(_ model: Model) async {
        guard !working else { return }
        asked += 1; let mine = asked
        working = true; problem = nil; found = nil; keyRefused = false
        let result = await model.findYouTube(handle, key: key.trimmingCharacters(in: .whitespacesAndNewlines))
        guard mine == asked else { return }
        working = false
        switch result { case .success(let f): found = f; case .failure(let p): problem = p }
    }
    func take(_ model: Model) -> Bool {
        guard let found else { return false }
        guard YouTubeKey.save(key) else { keyRefused = true; return false }
        model.connectYouTube(found); clear()
        return true
    }
}

struct YouTubeSetup: View {
    @ObservedObject var form: YouTubeForm
    @ObservedObject var model: Model
    let byHand: () -> Void       // no key: the channels one by one

    var body: some View {
        if model.youtube != nil {
            note(Language.pick("Already on. See Settings → Connections.", "Уже ввімкнено. Див. Налаштування → «Підключення»."))
        } else if let found = form.found {
            let changes = model.youtubeChanges(found)
            Text(verbatim: Language.pick("Subscriptions: \(found.channels.count), new: \(changes.new.count)", "Підписок: \(found.channels.count), з них нових: \(changes.new.count)"))
            names(Language.pick("Will be added", "Буде додано"), changes.new)
            names(Language.pick("Not in your subscriptions, will stay", "Немає у підписках, залишаться"), changes.others)
            if form.keyRefused { trouble(Language.pick("The Keychain didn't take the key. Try again.", "В’язка (Keychain) не прийняла ключ. Спробуйте ще раз.")) }
        } else {
            TextField(Language.pick("Your YouTube handle", "Ваш псевдонім на YouTube"), text: $form.handle, prompt: Text(verbatim: "@name"))
            SecureField(Language.pick("Google API key", "Ключ Google API"), text: $form.key)
            if let p = form.problem { trouble(SettingsView.youtubeProblem(p)) }
            note(Language.pick("Adds and removes channels as you subscribe and unsubscribe. Your subscriptions must be public. The key stays in your Keychain and goes only to Google.",
                               "Додає і прибирає канали, коли ви підписуєтеся чи відписуєтеся. Підписки мають бути відкритими. Ключ зберігається у вашій В’язці (Keychain) і надсилається лише Google."))
            LabeledContent {
                Button(Language.pick("Add channels one by one", "Додавати канали по одному")) { byHand() }
            } label: {
                Link(Language.pick("How to get a key", "Як отримати ключ"), destination: URL(string: "https://github.com/ryubabkin/mascot/blob/main/docs/install.md#youtube-subscriptions")!)
            }
        }
    }
    @ViewBuilder private func names(_ title: String, _ all: [String]) -> some View {
        if !all.isEmpty {
            DisclosureGroup { ScrollView { note(all.joined(separator: ", ")).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 120) } label: { Text(verbatim: "\(title) · \(all.count)") }
        }
    }
    private func note(_ text: String) -> some View { Text(verbatim: text).font(.caption).foregroundStyle(.secondary) }
    private func trouble(_ text: String) -> some View { Text(verbatim: text).font(.caption).foregroundStyle(.red) }
}
