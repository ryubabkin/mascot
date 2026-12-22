// The YouTube part of the Connections page: how the subscriptions are kept in step. They are set up in the Add… form (YouTubeSetup.swift).
import SwiftUI

extension SettingsView {
    static func youtubeProblem(_ p: YouTube.Problem) -> String {
        switch p {
        case .handle: Language.pick("No channel has this handle. It looks like @name.", "Немає каналу з таким псевдонімом. Він має вигляд @name.")
        case .hidden: Language.pick("Your subscriptions are private. In YouTube: Settings → Privacy, turn off “Keep all my subscriptions private”.", "Ваші підписки приватні. На YouTube: Налаштування → Конфіденційність, вимкніть приватність підписок.")
        case .empty: Language.pick("YouTube returned an empty list, so nothing was changed.", "YouTube повернув порожній список, тож нічого не змінено.")
        case .noKey: Language.pick("The key couldn't be read from your Keychain. It tries again in an hour.", "Не вдалося прочитати ключ із В’язки (Keychain). Наступна спроба за годину.")
        case .key: Language.pick("Google didn't accept the key.", "Google не прийняв ключ.")
        case .service: Language.pick("The key can't use YouTube Data API v3. Turn that API on in Google Cloud and allow it for the key.", "Ключ не має доступу до YouTube Data API v3. Увімкніть цей API в Google Cloud і дозвольте його для ключа.")
        case .quota: Language.pick("The key's limit for today is used up. It tries again tomorrow.", "Денний ліміт ключа вичерпано. Наступна спроба завтра.")
        case .network: Language.pick("YouTube can't be reached right now.", "Немає зв’язку з YouTube.")
        }
    }

    @ViewBuilder var youtubeSection: some View {
        Section {
            if let y = model.youtube { youtubeConnected(y) }
            else {
                LabeledContent {
                    Button(Language.pick("Set up…", "Налаштувати…")) { followForm.start(model, .youtube) }
                } label: {
                    label(Language.pick("Follow my subscriptions", "Стежити за моїми підписками"),
                          Language.pick("Adds and removes channels as you subscribe and unsubscribe.", "Додає і прибирає канали, коли ви підписуєтеся чи відписуєтеся."))
                }
            }
        } header: { Text("YouTube") }
        .sheet(isPresented: $followForm.open) { FollowSheet(form: followForm, model: model) }
    }

    @ViewBuilder private func youtubeConnected(_ y: YouTubeList) -> some View {
        let count = model.follows.filter { $0.list == YouTube.tag }.count
        LabeledContent {
            HStack {
                Button(Language.pick("Sync now", "Оновити")) { model.syncYouTube(now: Date()) }.disabled(model.youtubeBusy)
                Button(Language.pick("Disconnect", "Від’єднати")) { if model.disconnectYouTube() { YouTubeKey.delete() } }
            }
        } label: {
            label(Language.pick("Subscriptions of \(y.handle)", "Підписки \(y.handle)"),
                  Language.pick("Channels: \(count). Synced daily", "Каналів: \(count). Оновлюється щодня") + (y.checked.map { Language.pick(", last ", ", востаннє ") + queueTime($0) } ?? "") + ".")
        }
        if let p = y.problem {
            status(Self.youtubeProblem(p), problem: true)
            // A new key or handle is given the way the first was; the channels stay meanwhile.
            if [.noKey, .key, .service].contains(p) { status(Language.pick("To use another key, disconnect and set it up again. The channels stay.", "Щоб узяти інший ключ, від’єднайте і налаштуйте знову. Канали залишаться.")) }
        }
        if !y.gone.isEmpty {
            LabeledContent {
                HStack {
                    Button(Language.pick("Remove", "Прибрати")) { model.youtubeGone(remove: true) }
                    Button(Language.pick("Keep", "Залишити")) { model.youtubeGone(remove: false) }
                }
            } label: {
                label(Language.pick("Gone from your subscriptions: \(y.gone.count)", "Зникли з підписок: \(y.gone.count)"),
                      model.follows.filter { f in YouTube.channel(of: f).map(y.gone.contains) == true }.map(\.name).joined(separator: ", "))
            }
        }
        if !y.dropped.isEmpty {
            LabeledContent { Button(Language.pick("Follow again", "Стежити знову")) { model.youtubeBringBack() } } label: {
                label(Language.pick("Removed here: \(y.dropped.count)", "Прибрано тут: \(y.dropped.count)"),
                      Language.pick("You're still subscribed on YouTube, but they aren't followed.", "Ви досі підписані на YouTube, але \(Persona.nameUk) за ними не стежить."))
            }
        }
    }
}
