// The News page: the morning briefing (Settings+Briefing.swift), what it follows, the folders it watches, the queue.
import SwiftUI

extension SettingsView {
    @ViewBuilder var newsPage: some View {
        briefingSection
        // Added by asking it; each can be removed here.
        Section {
            ForEach(model.follows) { f in
                LabeledContent { Button(Language.pick("Remove", "Прибрати")) { _ = model.stopFollowing([f]) } } label: { label(f.name, Self.followDetail(f)) }
            }
            if model.follows.isEmpty { status(Language.pick("Nothing yet. Ask it to follow a channel, a blog, a page or a topic.", "Поки нічого. Попросіть його стежити за каналом, блогом, сторінкою чи темою.")) }
        } header: { Text(Language.pick("What it follows", "За чим він стежить")) }
        footer: { status(Language.pick("Feeds and pages use no tokens. Topics and connectors do.", "Стрічки й сторінки не витрачають токенів, а теми й конектори витрачають.")) }
        if !model.watches.isEmpty {
            Section {
                ForEach(model.watches) { w in
                    LabeledContent(w.title) { Button(Language.pick("Remove", "Прибрати")) { model.stopWatch(w.id) } }
                }
            } header: { Text(Language.pick("Folders and pages it watches", "Папки й сторінки, за якими він наглядає")) }
        }
        Section {
                if model.inboxStorageFailed {
                    status(Language.pick("The queue could not be saved. Check disk space.", "Не вдалося зберегти чергу. Перевірте вільне місце на диску."))
                }
                if model.presenting || model.sharedHolds {
                    status(Language.pick("Hidden during screen sharing or recording.", "Приховано під час показу чи запису екрана."))
                } else {
                    TimelineView(.periodic(from: .now, by: 60)) { time in
                        queueDetails(time.date)
                    }
                }
        } header: { Text(Language.pick("Queue", "Черга")) }
    }
    private func queueTime(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).hour().minute()
            .locale(Locale(identifier: Language.isUkrainian ? "uk_UA" : "en_US")))
    }

    private func queueLabel(_ key: String) -> String {
        let labels = [
            "sticker due": "стікер зі строком", "sticker": "стікер", "task": "завдання",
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
            return pending.audio == nil ? Language.pick("Shown, not seen yet", "Показано, ще не побачено") :
                Language.pick("Speaking", "Озвучення")
        }
        switch item.delivery {
        case .spoken: return Language.pick("Spoken", "Озвучено")
        case .acknowledged: return Language.pick("Seen", "Побачено")
        case .interrupted: return Language.pick("Interrupted, still waiting", "Перервано, ще в черзі")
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
                            key == "newsLater" ? Language.pick("Back in the queue", "Знову в черзі") : Language.pick("Told", "Розказано")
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
                status(Language.pick("It looks around only with Claude in the cloud, online.", "Він роздивляється довкола лише з Claude у хмарі, онлайн."))
            } else if let resume = health.resume, resume > now {
                let reason = queueLabel(health.recent.first(where: { $0.outcome != "cap" && $0.outcome != "local" })?.outcome ?? "other")
                status(Language.pick("No looks until \(queueTime(resume)): \(reason)", "Без поглядів до \(queueTime(resume)): \(reason)"), problem: true)
            } else if let hold = model.unaskedHold(now: now) {
                status(Language.pick("Waits during \(hold).", "Чекає: \(queueLabel(hold))."))
            } else {
                status(Language.pick("\(Persona.name) chooses when to tell you.", "\(Persona.nameUk) сам вирішує, коли розповісти."))
            }
            newsRows(queue.waiting, "Waiting", "У черзі", key: "newsWaiting")
            newsRows(queue.postponed, "Postponed", "Відкладено", key: "newsLater")
            newsRows(queue.delivered, "Told", "Розказано", key: "newsTold")
            fold("Expired · \(queue.expired.count)", "Строк минув · \(queue.expired.count)", key: "newsExpired") {
                status(Language.pick("The last 20 since it started. Their text is not kept.", "Останні 20 від запуску. Їхній текст не зберігається."))
                ForEach(queue.expired) { item in
                    Text(verbatim: "#\(item.n) · \(queueLabel(item.category)) · \(queueTime(item.at))")
                }
            }
            fold("Recent looks · \(health.recent.count)", "Останні погляди · \(health.recent.count)", key: "newsLooks") {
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
