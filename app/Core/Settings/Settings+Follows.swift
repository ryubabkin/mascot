// The Follows tab: what it follows for the user.
import SwiftUI

extension SettingsView {
    // What it follows for the user: added by asking it; each can be stopped here.
    var followsTab: some View {
        SwiftUI.Form {
            Section {
                ForEach(model.follows) { f in
                    LabeledContent {
                        Button(Language.pick("Stop following", "Відписатися")) { model.follows.removeAll { $0.id == f.id }; model.followsChanged() }
                    } label: {
                        Text(verbatim: f.name)
                        Text(verbatim: Self.followDetail(f))
                    }
                }
                if model.follows.isEmpty { status(Language.pick("Nothing yet. Ask it to follow a channel, a blog, a release page or a topic.", "Поки нічого. Попросіть його стежити за каналом, блогом, сторінкою релізів чи темою.")) }
            } header: { Text(Language.pick("What it follows for you", "За чим він стежить для вас")).font(.headline) }
            footer: { status(Language.pick("A feed is read by the app itself, hourly unless you asked otherwise, with no tokens; what is new waits to be told, and whether and when it is worth a word is its own choice. A topic with no feed is looked up on the web, daily unless you asked otherwise; that takes tokens, all due topics in one lookup. Something followed through a connector you added is checked the same way, with only that connector's tools that read; mail is listed, never opened. A web page itself is fetched by the app at its pace, with no tokens, and a change or the words you named are told at once; it ends at its date.", "Стрічку читає сам застосунок, щогодини, якщо ви не просили інакше, без токенів; нове чекає своєї черги, а чи й коли про нього казати — його власний вибір. Тему без стрічки шукають в інтернеті, щодня, якщо ви не просили інакше; це коштує токенів, усі теми разом за один пошук. Те, за чим стежать через доданий вами конектор, перевіряють так само, лише його інструментами для читання; пошту лише переглядають, листи не відкривають. Саму вебсторінку застосунок відкриває у своєму темпі, без токенів, і про зміну чи названі вами слова каже одразу; стеження закінчується у свою дату.")) }
        }
        .formStyle(.grouped)
        .modifier(Fitted())
    }
    static func followDetail(_ f: Follow) -> String {
        let when = DateFormatter(); when.dateFormat = "EEE HH:mm"; when.locale = Locale(identifier: Language.isUkrainian ? "uk_UA" : "en_US")
        let checked = f.checked.map { Language.pick("checked ", "перевірено ") + when.string(from: $0) } ?? Language.pick("not checked yet", "ще не перевірено")
        let every = Language.pick("every \(f.hours) h", "кожні \(f.hours) год")
        switch f.kind {
        case .feed:
            let trouble = f.failures > 0 ? Language.pick(" · unreachable lately", " · останнім часом недоступна") : ""
            return "\(Watch.pageName(f.source)) · \(every) · \(checked)\(trouble)"
        case .search:
            let trouble = f.failures > 0 ? Language.pick(" · failed lately", " · останнім часом не вдалося") : ""
            return Language.pick("web search: ", "пошук в інтернеті: ") + "\(f.source) · \(every) · \(checked)\(trouble)"
        case .page:
            let trouble = f.failures > 0 ? Language.pick(" · unreachable lately", " · останнім часом недоступна") : ""
            let until = f.ends.map { Language.pick(" · until ", " · до ") + when.string(from: $0) } ?? ""
            return f.pageTitle + " · " + Language.pick("every \(f.pageMinutes) min", "кожні \(f.pageMinutes) хв") + until + " · \(checked)\(trouble)"
        case .connector:
            let trouble = f.failures > 0 ? Language.pick(" · failed lately", " · останнім часом не вдалося") : ""
            return Language.pick("through ", "через ") + "\(f.connector ?? "?"): \(f.source) · \(every) · \(checked)\(trouble)"
        }
    }
}
