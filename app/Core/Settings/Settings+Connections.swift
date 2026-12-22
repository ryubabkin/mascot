// The Connections page: the services and apps it is connected to, each with its switch, its key and what it is sent.
import SwiftUI

extension SettingsView {
    @ViewBuilder var connectionsPage: some View {
        Section {
            ForEach(model.connectors) { c in
                Toggle(isOn: Binding(get: { !picks.off.contains(c.key) }, set: { model.setConnector(c, disabled: !$0); picks.refresh() })) { label(c.name, c.state) }
            }
            if model.inboxStorageFailed {
                status(Language.pick("The waiting news could not be saved. Check disk space before turning a connector back on.",
                                     "Не вдалося зберегти новини, що чекають. Перевірте місце на диску, перш ніж знову вмикати конектор."), problem: true)
            }
            if !model.connectorNote.isEmpty { status(model.connectorNote) }
            Button(Language.pick("Check now", "Перевірити")) { picks.refresh(); model.askForConnectors() }.disabled(model.busy)
        } header: { Text(Language.pick("Connectors", "Конектори")) }
        footer: { status(Language.pick("Turning one off deletes its waiting news.", "Якщо вимкнути конектор, його новини, що чекають, зникнуть.")) }
        // The judge: off by default; the key lives in the Keychain and goes only to TypeSafe.
        Section {
            Toggle(isOn: Binding(get: { judgeForm.saved ? judge : judgeForm.asking }, set: { switchJudge($0) })) {
                label(Language.pick("Quick actions with TypeSafe", "Швидкі дії через TypeSafe"),
                      Language.pick("Sends TypeSafe the words of short requests, and the app's name when you select text. Never files or the text itself.",
                                    "Надсилає TypeSafe слова коротких запитів і назву програми, де ви виділили текст. Файли й сам текст не надсилає."))
            }
            // The key's row is always there once one is kept, whether the switch is on or off.
            if judgeForm.saved && !judgeForm.asking {
                LabeledContent {
                    HStack {
                        Button(Language.pick("Replace…", "Замінити…")) { judgeForm.key = ""; judgeForm.failed = false; judgeForm.asking = true }
                        Button(Language.pick("Delete", "Видалити")) { deleteJudgeKey() }
                    }
                } label: {
                    label(Language.pick("TypeSafe key", "Ключ TypeSafe"), Language.pick("Saved in your Keychain.", "Збережено у вашій В’язці (Keychain)."))
                }
            }
            if judgeForm.asking {
                SecureField(Language.pick("TypeSafe key", "Ключ TypeSafe"), text: $judgeForm.key).onSubmit { saveJudgeKey() }
                HStack {
                    Button(Language.pick("Save key", "Зберегти ключ")) { saveJudgeKey() }.disabled(judgeForm.key.isEmpty)
                    Button(Language.pick("Cancel", "Скасувати")) { judgeForm.asking = false; judgeForm.key = ""; judgeForm.failed = false }
                }
                if !judgeForm.saved { status(Language.pick("Kept in your Keychain. Nothing is sent until you save it.", "Зберігається у вашій В’язці (Keychain). До збереження нічого не надсилається.")) }
                if judgeForm.failed { status(Language.pick("The Keychain didn't take the key. Try again.", "В’язка (Keychain) не прийняла ключ. Спробуйте ще раз."), problem: true) }
            }
            if judge && judgeForm.saved {
                Toggle(isOn: $judgeFeedTitles) { label(Language.pick("Group related news", "Групувати пов’язані новини"), Language.pick("Sends headlines to TypeSafe.", "Надсилає заголовки до TypeSafe.")) }
            }
        } header: { Text("TypeSafe") }
        youtubeSection
        // The names of today's all-day events in the chosen calendars go to its looks. Calendars are made in macOS's Calendar.
        Section {
            // Read through the stored property: the page redraws when the choice changes.
            let all = model.macTools.eventCalendars(), chosen = Model.calendarIds(holidayCalendars), off = Model.calendarIds(calendarsOff)
            let read = all.filter { !off.contains($0.id) }.count
            if all.isEmpty { status(Language.pick("Needs access to Calendars: allow it in General.", "Потрібен доступ до Календарів: дозвольте його в розділі «Загальне».")) }
            else {
                LabeledContent { Button(Language.pick("Open Calendar", "Відкрити Календар")) { Self.openCalendar() } } label: {
                    label(Language.pick("Events, alerts and birthdays", "Події, нагадування про них і дні народження"),
                          Language.pick("From the calendars in the Calendar app. Add new ones there; turn off here what \(Persona.name) should skip.", "З календарів програми «Календар». Нові додавайте там, а тут вимкніть ті, які не треба читати."))
                }
                fold("Calendars it reads · \(read) of \(all.count)", "Календарі, які він читає · \(read) з \(all.count)", key: "calendarsRead") {
                    ForEach(all, id: \.id) { c in Toggle(isOn: Binding(get: { !off.contains(c.id) }, set: { readCalendar(c.id, $0) })) { Text(verbatim: Self.calendarName(c)) } }
                }
                LabeledContent {
                    Menu(Language.pick("Add…", "Додати…")) {
                        ForEach(all.filter { !chosen.contains($0.id) }, id: \.id) { c in Button { chooseHoliday(c.id, true) } label: { Text(verbatim: Self.calendarName(c)) } }
                        Divider()
                        Button(Language.pick("Another one: open Calendar", "Інший: відкрити Календар")) { Self.openCalendar() }
                    }.fixedSize()
                } label: {
                    label(Language.pick("Dress up for holidays", "Вбиратися до свят"), Language.pick("Choose calendars of public holidays. Claude sees the names of their all-day events today.", "Виберіть календарі державних свят. Claude бачить назви їхніх сьогоднішніх подій на весь день."))
                }
                ForEach(all.filter { chosen.contains($0.id) }, id: \.id) { c in
                    LabeledContent { Button(Language.pick("Remove", "Прибрати")) { chooseHoliday(c.id, false) } } label: { label(Self.calendarName(c), Language.pick("Dresses up for its holidays", "Вбирається до його свят")) }
                }
            }
        } header: { Text(Language.pick("Calendars", "Календарі")) }
        Section {
            Toggle(isOn: Binding(get: { hooks.installed }, set: { hooks.run($0 ? "install" : "remove") })) {
                label(Language.pick("Tell me when Claude Code needs me", "Казати, коли Claude Code чекає на мене"),
                      Language.pick("Adds three hooks to your Claude Code settings.", "Додає три хуки до ваших налаштувань Claude Code."))
            }
            .disabled(hooks.working)
            .onAppear { hooks.run("status") }
            if !hooks.problem.isEmpty { status(hooks.problem, problem: true) }
        } header: { Text("Claude Code") }
    }
    static func calendarName(_ c: (id: String, title: String, account: String)) -> String { c.account.isEmpty ? c.title : "\(c.title) (\(c.account))" }
    static func openCalendar() { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Calendar.app")) }
    func readCalendar(_ id: String, _ on: Bool) {
        var ids = Model.calendarIds(calendarsOff); if on { ids.remove(id) } else { ids.insert(id) }
        calendarsOff = ids.sorted().joined(separator: "\n")
        model.calendarsChanged()
    }
    func chooseHoliday(_ id: String, _ on: Bool) {
        var ids = Model.calendarIds(holidayCalendars); if on { ids.insert(id) } else { ids.remove(id) }
        holidayCalendars = ids.sorted().joined(separator: "\n")
    }
    // Without a key nothing can be asked, so the switch goes off with it.
    func deleteJudgeKey() { JudgeKey.delete(); judgeForm.saved = false; judge = false; model.sendJudge() }

    // One switch: on, it asks for the key first when none is kept; nothing goes to TypeSafe before that.
    func switchJudge(_ on: Bool) {
        judgeForm.failed = false
        if on, !judgeForm.saved { judgeForm.asking = true; return }
        judgeForm.asking = false; judgeForm.key = ""
        judge = on
        model.sendJudge()
    }
}
