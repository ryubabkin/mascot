// The Follows tab: what it follows for the user.
import SwiftUI

extension SettingsView {
    // What it follows for the user: added by asking it; each can be stopped here.
    var followsTab: some View {
        SwiftUI.Form {
            category("News queue", "Черга новин", key: "newsQueue") {
                if model.inboxStorageFailed {
                    status(Language.pick("The inbox could not be saved. Check available disk space.", "Не вдалося зберегти чергу. Перевірте вільне місце на диску."))
                }
                if model.presenting || model.sharedHolds {
                    status(Language.pick("Hidden during screen sharing or recording.", "Приховано під час показу чи запису екрана."))
                } else {
                    TimelineView(.periodic(from: .now, by: 60)) { time in
                        queueDetails(time.date)
                    }
                }
            }
            Section {
                ForEach(model.follows) { f in
                    LabeledContent {
                        Button(Language.pick("Stop following", "Відписатися")) { _ = model.stopFollowing([f]) }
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
    private func queueTime(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).hour().minute()
            .locale(Locale(identifier: Language.isUkrainian ? "uk_UA" : "en_US")))
    }

    private func queueLabel(_ key: String) -> String {
        let labels = [
            "sticker due": "наліпка зі строком", "sticker": "наліпка", "task": "завдання",
            "calendar": "календар", "feed": "стрічка", "topic": "тема", "mail": "пошта",
            "connector": "конектор", "rate limit": "ліміт запитів", "auth": "потрібен вхід",
            "network": "мережа", "overloaded": "перевантаження", "timeout": "час вичерпано",
            "session ended": "сеанс завершився", "no stage line": "відповідь без дії",
            "other": "інша помилка", "silent": "без слів", "words": "відповідь",
            "cap": "вичерпано бюджет", "local": "локальна модель", "quiet hours": "тихі години",
            "focus": "зосередження", "a call": "дзвінок"
        ]
        return Language.pick(key, labels[key] ?? key)
    }

    private func newsStatus(_ item: Fact) -> String? {
        if let pending = model.pendingNews, pending.numbers.contains(item.n) {
            return pending.audio == nil ? Language.pick("Displayed · awaiting acknowledgment", "Показано · очікує підтвердження") :
                Language.pick("Speaking", "Озвучення")
        }
        switch item.delivery {
        case .spoken: return Language.pick("Spoken", "Озвучено")
        case .acknowledged: return Language.pick("Acknowledged", "Підтверджено")
        case .interrupted: return Language.pick("Interrupted · still waiting", "Перервано · ще в черзі")
        case nil: return nil
        }
    }

    private func newsRows(_ facts: [Fact], _ en: String, _ uk: String, key: String) -> some View {
        fold("\(en) · \(facts.count)", "\(uk) · \(facts.count)", key: key) {
            ForEach(facts) { item in
                let date = key == "newsWaiting" ? item.added : key == "newsLater" ? item.returnsAt : item.told
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "#\(item.n) · \(item.source) · \(queueLabel(item.category))").font(.subheadline.weight(.medium))
                    Text(verbatim: item.text).fixedSize(horizontal: false, vertical: true)
                    if let delivery = newsStatus(item) { status(delivery) }
                    if let url = URL(string: item.link), url.scheme == "https", url.host != nil {
                        Link(Language.pick("Open source", "Відкрити джерело"), destination: url).font(.caption)
                    }
                    if let date {
                        let when = key == "newsWaiting" ? Language.pick("Added", "Додано") :
                            key == "newsLater" ? Language.pick("Eligible again", "Знову в черзі") : Language.pick("Told", "Повідомлено")
                        status("\(when) \(queueTime(date))")
                    }
                }.padding(.vertical, 3)
            }
        }
    }

    private func queueDetails(_ now: Date) -> some View {
        let queue = model.newsSnapshot(now: now), health = model.lookHealth
        return VStack(alignment: .leading, spacing: 6) {
            if model.lookImpossible {
                status(Language.pick("Background looks require an online Claude session.", "Для фонового перегляду потрібен активний сеанс Claude у мережі."))
            } else if let resume = health.resume, resume > now {
                let reason = queueLabel(health.recent.first(where: { $0.outcome != "cap" && $0.outcome != "local" })?.outcome ?? "other")
                status(Language.pick("Background looks paused until \(queueTime(resume)) · \(reason)", "Фонові перегляди призупинено до \(queueTime(resume)) · \(reason)"), problem: true)
            } else if let hold = model.unaskedHold(now: now) {
                status(Language.pick("Announcements paused during \(hold).", "Повідомлення призупинено · \(queueLabel(hold))"))
            } else {
                status(Language.pick("Buddy chooses when to speak. Returning reminders follow unheard news.", "Buddy вирішує, коли говорити. Повторні нагадування йдуть після нових повідомлень."))
            }
            newsRows(queue.waiting, "Waiting", "У черзі", key: "newsWaiting")
            newsRows(queue.postponed, "Postponed", "Відкладено", key: "newsLater")
            newsRows(queue.delivered, "Delivered", "Повідомлено", key: "newsTold")
            fold("Expired · \(queue.expired.count)", "Строк минув · \(queue.expired.count)", key: "newsExpired") {
                status(Language.pick("Up to 20 missed items this session. No expired text is kept here.", "До 20 пропущених за цей сеанс. Текст не зберігається."))
                ForEach(queue.expired) { item in
                    Text(verbatim: "#\(item.n) · \(queueLabel(item.category)) · \(queueTime(item.at))")
                }
            }
            fold("Recent looks · \(health.recent.count)", "Останні перегляди · \(health.recent.count)", key: "newsLooks") {
                status(Language.pick("A reply can still be held until you're free.", "Відповідь може чекати, доки ви звільнитеся."))
                ForEach(health.recent) { item in
                    Text(verbatim: "\(queueTime(item.at)) · \(queueLabel(item.outcome))")
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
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
