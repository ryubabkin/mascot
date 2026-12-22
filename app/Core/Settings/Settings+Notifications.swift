// The Notifications page: when it may speak up unasked, the morning briefing (Settings+Briefing.swift), what it follows,
// and what waits to be told.
import SwiftUI

extension SettingsView {
    @ViewBuilder var notificationsPage: some View {
        Section {
            // The one gate for anything unasked (Unasked.swift): calls, focus and a shared screen hold it too.
            LabeledContent {
                HStack {
                    hourPicker($quietFrom)
                    Text("–")
                    hourPicker($quietTo)
                }
            } label: {
                label(Language.pick("Quiet hours", "Тихі години"), quietFrom == quietTo
                      ? Language.pick("None: choose two different hours.", "Немає: виберіть дві різні години.")
                      : Language.pick("Nothing unasked. Your timers still ring.", "Не турбує сам. Ваші таймери дзвонять."))
            }
            .onChange(of: quietFrom) { model.sendAllowance() }
            .onChange(of: quietTo) { model.sendAllowance() }
            Toggle(isOn: $urgentAppear) {
                label(Language.pick("Show urgent messages anyway", "Усе одно показувати термінове"),
                      Language.pick("Silently, during quiet hours, calls and focus.", "Без звуку: у тихі години, під час дзвінків і зосередження."))
            }
            // Its own pace of speaking up when something waits (Queue.swift): shown, never set here; Reset starts it over.
            let every = Model.minutesText(pace > 0 ? Model.paceKept(pace) : Model.paceDefault)
            LabeledContent {
                Button(Language.pick("Reset", "Скинути")) { pace = 0; model.attention = AttentionHistory(); model.sceneLearning = SceneLearning() }
                    .disabled(pace == 0 && model.attention.isEmpty && model.sceneLearning.isEmpty)
            } label: {
                label(Language.pick("How often it speaks up", "Як часто озивається"),
                      Language.pick("About every \(every), learned from your reactions.", "Приблизно раз на \(every.replacingOccurrences(of: "min", with: "хв")), за вашими реакціями."))
            }
        } header: { Text(Language.pick("When it may speak up", "Коли він може озиватися")) }
        briefingSection
        Section {
            LabeledContent {
                Button(Language.pick("Add…", "Додати…")) { followForm.start(model) }
            } label: {
                label(Language.pick("Tell me what's new", "Розповідати про нове"), Language.pick("Channels, sites and folders use no tokens. Topics and connectors do.", "Канали, сайти й папки не витрачають токенів, а теми й конектори витрачають."))
            }
            // The YouTube subscriptions kept in step (Settings+YouTube.swift) are one row, opened to see them.
            let listed = model.youtube == nil ? [] : model.follows.filter { $0.list == YouTube.tag }
            ForEach(model.follows.filter { f in !listed.contains { $0.id == f.id } }) { followRow($0) }
            if !listed.isEmpty {
                fold("YouTube subscriptions · \(listed.count)", "Підписки YouTube · \(listed.count)", key: "youtubeFollows") { ForEach(listed) { followRow($0) } }
            }
            ForEach(model.watches) { w in
                LabeledContent { Button(Language.pick("Remove", "Прибрати")) { model.stopWatch(w.id) } } label: { label(w.title, Language.pick("Tells you once", "Повідомить один раз")) }
            }
        } header: { Text(Language.pick("Following", "Стежить")) }
        .sheet(isPresented: $followForm.open) { FollowSheet(form: followForm, model: model) }
        Section {
            if model.inboxStorageFailed {
                status(Language.pick("The list could not be saved. Check disk space.", "Не вдалося зберегти список. Перевірте вільне місце на диску."), problem: true)
            }
            if model.presenting || model.sharedHolds {
                status(Language.pick("Hidden during screen sharing or recording.", "Приховано під час показу чи запису екрана."))
            } else {
                TimelineView(.periodic(from: .now, by: 60)) { time in
                    queueDetails(time.date)
                }
            }
        } header: { Text(Language.pick("Waiting to be told", "Чекає, щоб розповісти")) }
    }
    private func followRow(_ f: Follow) -> some View {
        LabeledContent { Button(Language.pick("Remove", "Прибрати")) { _ = model.stopFollowing([f]) } } label: { label(f.name, Self.followDetail(f)) }
    }
    private func hourPicker(_ hour: Binding<Int>) -> some View {
        Picker("", selection: hour) { ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) } }.labelsHidden().frame(width: 80)
    }
    func queueTime(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).hour().minute()
            .locale(Locale(identifier: Language.isUkrainian ? "uk_UA" : "en_US")))
    }

    func queueLabel(_ key: String) -> String {
        let labels = [
            "sticker due": "стікер зі строком", "sticker": "стікер", "task": "завдання",
            "calendar": "календар", "feed": "стрічка", "topic": "тема", "mail": "пошта",
            "connector": "конектор", "rate limit": "ліміт запитів", "auth": "потрібен вхід",
            "network": "мережа", "overloaded": "перевантаження", "timeout": "час вичерпано",
            "session ended": "не вдалася", "no stage line": "не вдалася",
            "other": "не вдалася", "silent": "нічого сказати", "words": "щось зробив",
            "cap": "денні токени вичерпано", "local": "локальна модель", "quiet hours": "тихі години",
            "focus": "зосередження", "a call": "дзвінок", "a shared screen": "показ екрана",
            "paused by shake": "ви попросили тиші", "desktop unavailable": "екран заблоковано"
        ]
        let english = ["paused by shake": "you asked for quiet", "desktop unavailable": "the screen is locked", "auth": "sign-in needed",
                       "session ended": "failed", "no stage line": "failed", "other": "failed", "silent": "nothing to say", "words": "did something",
                       "cap": "daily tokens used up", "local": "local model"]
        return Language.pick(english[key] ?? key, labels[key] ?? key)
    }

    private func newsStatus(_ item: Fact) -> String? {
        if let pending = model.pendingNews, pending.numbers.contains(item.n) {
            return pending.audio == nil ? Language.pick("Shown, not seen yet", "Показано, ще не побачено") :
                Language.pick("Speaking", "Озвучення")
        }
        switch item.delivery {
        case .spoken: return Language.pick("Spoken", "Озвучено")
        case .acknowledged: return Language.pick("Seen", "Побачено")
        case .interrupted: return Language.pick("Interrupted, still waiting", "Перервано, ще чекає")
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
                            key == "newsLater" ? Language.pick("Can be told again", "Можна розповісти знову") : Language.pick("Told", "Розказано")
                        status("\(when) \(queueTime(date))")
                    }
                }.padding(.vertical, 3)
            }
        }
    }

    // Why the background checks stand still, and what helps, in the user's words.
    private func troubleText(_ reason: String?) -> String {
        switch reason {
        case "auth": Language.pick("Claude Code is signed out. Run “claude auth login” in Terminal.", "Claude Code не ввійшов в обліковий запис. Виконайте «claude auth login» у Терміналі.")
        case "rate limit": Language.pick("Your Claude limit is reached for now.", "Ліміт Claude поки що вичерпано.")
        case "overloaded": Language.pick("Claude is overloaded.", "Claude перевантажений.")
        case "network": Language.pick("Claude can't be reached.", "Немає зв’язку з Claude.")
        default: Language.pick("The last background check failed.", "Остання фонова перевірка не вдалася.")
        }
    }
    @ViewBuilder private func whyWaiting(_ now: Date, waiting: Int) -> some View {
        let clock = { (d: Date) in d.formatted(.dateTime.hour().minute().locale(Locale(identifier: Language.isUkrainian ? "uk_UA" : "en_US"))) }
        if model.lookImpossible {
            status(Language.pick("It tells you by itself only with Claude in the cloud, online.", "Сам він розповідає лише з Claude у хмарі, онлайн."))
        } else if let resume = model.lookHealth.resume, resume > now {
            HStack {
                status(troubleText(model.lookHealth.trouble) + Language.pick(" It tries again at \(clock(resume)).", " Спробує знову о \(clock(resume))."), problem: true)
                Spacer()
                Button(Language.pick("Try now", "Спробувати зараз")) { model.tryClaudeNow() }
            }
        } else if waiting == 0 {
            status(Language.pick("Nothing is waiting.", "Нічого не чекає."))
        } else if let hold = model.unaskedHold(now: now) {
            status(Language.pick("On hold: \(queueLabel(hold)).", "На паузі: \(queueLabel(hold))."))
        } else if let next = model.nextChance(now: now) {
            status(Language.pick("\(Persona.name) picks the moment. Next chance: about \(clock(next)).", "\(Persona.nameUk) сам обирає момент. Наступна нагода: близько \(clock(next))."))
        } else {
            status(Language.pick("\(Persona.name) picks the moment, when you're here and not talking.", "\(Persona.nameUk) сам обирає момент, коли ви поруч і не розмовляєте."))
        }
    }

    private func queueDetails(_ now: Date) -> some View {
        let queue = model.newsSnapshot(now: now)
        return VStack(alignment: .leading, spacing: 6) {
            whyWaiting(now, waiting: queue.waiting.count)
            if !queue.waiting.isEmpty {
                Button(Language.pick("Tell me now", "Розповісти зараз")) { model.tellWaiting() }.disabled(!model.mayTellWaiting)
            }
            newsRows(queue.waiting, "Waiting", "Чекає", key: "newsWaiting")
            newsRows(queue.postponed, "Postponed", "Відкладено", key: "newsLater")
            newsRows(queue.delivered, "Told", "Розказано", key: "newsTold")
            fold("Expired · \(queue.expired.count)", "Строк минув · \(queue.expired.count)", key: "newsExpired") {
                status(Language.pick("The last 20 since it started. Their text is not kept.", "Останні 20 від запуску. Їхній текст не зберігається."))
                ForEach(queue.expired) { item in
                    Text(verbatim: "#\(item.n) · \(queueLabel(item.category)) · \(queueTime(item.at))")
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
