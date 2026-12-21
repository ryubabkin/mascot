// The Advanced category of the Settings tab: connectors, the builder, the companion, the judge, the logs.
import SwiftUI

extension SettingsView {
    // Advanced: Claude Code's connectors, the builder, the companion; the logs.
    @ViewBuilder var advanced: some View {
        category("Advanced", "Додатково", key: "advanced") {
            // The judge: off by default; the key lives in the Keychain and goes only to TypeSafe.
            Group { subhead(Language.pick("Quick judge", "Швидкий суддя"))
                // The key first: the switch does nothing without it.
                if judgeForm.saved {
                    LabeledContent(Language.pick("TypeSafe key", "Ключ TypeSafe")) {
                        Button(Language.pick("Delete", "Видалити")) { JudgeKey.delete(); judgeForm.saved = false; judge = false; model.sendJudge() }
                    }
                    .help(tip("Saved in your Keychain.", "Збережено у вашій Keychain."))
                } else {
                    SecureField(Language.pick("TypeSafe key", "Ключ TypeSafe"), text: $judgeForm.key)
                        .onSubmit { saveJudgeKey() }
                        .help(tip("Paste the key and press Return. Kept in your Keychain, never in a file.", "Вставте ключ і натисніть Return. Зберігається у вашій Keychain, ніколи у файлі."))
                    Button(Language.pick("Save key", "Зберегти ключ")) { saveJudgeKey() }.disabled(judgeForm.key.isEmpty)
                    if judgeForm.failed { status(Language.pick("The Keychain didn't take the key. Try again.", "Keychain не прийняла ключ. Спробуйте ще раз."), problem: true) }
                }
                Toggle(Language.pick("Quick judge (TypeSafe Jev)", "Швидкий суддя (TypeSafe Jev)"), isOn: Binding(get: { judge }, set: { judge = $0; model.sendJudge() }))
                    .help(tip("On: simple requests (sound, playback, a timer, the time) are done in a fraction of a second, the face reacts at once, and a selection made while it isn't attending may wake it. What goes to TypeSafe: the words of each request of 200 characters or fewer, with no files or selected or copied text, on the cloud engine only; for a selection, the app's name, the size and your last request, never the selected text. Off: nothing goes there. Needs the key above.",
                              "Увімкнено: прості запити (звук, відтворення, таймер, час) виконуються за частку секунди, обличчя реагує одразу, а виділення, зроблене, поки він не слухає, може його розбудити. Що йде до TypeSafe: слова кожного запиту до 200 символів, без файлів і виділеного чи скопійованого тексту, лише з хмарним рушієм; для виділення — назва програми, розмір і ваш останній запит, ніколи не виділений текст. Вимкнено: туди нічого не йде. Потрібен ключ вище."))
                if judge {
                    Toggle(Language.pick("Send feed headlines to TypeSafe to find related stories", "Надсилати заголовки стрічок до TypeSafe для пошуку пов’язаних новин"), isOn: $judgeFeedTitles)
                }
                status(judge && !judgeForm.saved ? Language.pick("Save the key above: until then nothing goes to TypeSafe.", "Збережіть ключ вище: доти до TypeSafe нічого не йде.")
                       : Language.pick("While this is on, TypeSafe gets the words of each short request (200 characters or fewer, no files or selected text, cloud engine only) and, for a selection made while it isn't attending, the app's name and size and your last request: never the selected text.",
                                       "Поки це ввімкнено, TypeSafe отримує слова кожного короткого запиту (до 200 символів, без файлів і виділеного тексту, лише хмарний рушій), а для виділення, зробленого, поки він не слухає, — назву програми, розмір і ваш останній запит, ніколи не виділений текст."), problem: judge && !judgeForm.saved)
            }
            fold("Connectors", "Конектори", key: "connectors") {
                ForEach(model.connectors) { c in
                    Toggle(isOn: Binding(get: { !picks.off.contains(c.key) }, set: { model.setConnector(c, disabled: !$0); picks.refresh() })) { Text(verbatim: c.name) }
                        .help(c.state)
                }
                status(Language.pick("Switching off a connector deletes its pending and delivered inbox items. Follow settings and local duplicate checks stay.",
                                     "Вимкнення конектора видаляє його непрочитані й уже повідомлені новини. Налаштування стеження й локальна перевірка повторів залишаються."))
                if model.inboxStorageFailed {
                    status(Language.pick("Couldn’t save the inbox. Check disk space before switching a connector back on.",
                                         "Не вдалося зберегти вхідні. Перевірте місце на диску перед повторним увімкненням конектора."), problem: true)
                }
                if !model.connectorNote.isEmpty { status(model.connectorNote) }
                Button(Language.pick("Check now", "Перевірити")) { picks.refresh(); model.askForConnectors() }.disabled(model.busy)
                    .help(tip("From Claude Code and your claude.ai account. Every tool asks first. Switches apply from your next request.", "З Claude Code і вашого облікового запису claude.ai. Кожен інструмент спершу питає. Перемикачі діють з наступного запиту."))
                ForEach(picks.freed, id: \.self) { tool in
                    LabeledContent(Connectors.label(tool)) { Button(Language.pick("Ask again", "Знову питати")) { picks.askAgain(tool) } }
                        .help(tip("Allowed with \"Always\" on a card; \"Ask again\" brings the card back.", "Дозволено кнопкою «Завжди» на картці; «Знову питати» повертає картку."))
                }
            }
            fold("Builder", "Будівельник", key: "builder") {
                ForEach(folders.all, id: \.self) { path in
                    LabeledContent((path as NSString).abbreviatingWithTildeInPath) { Button(Language.pick("Remove", "Прибрати")) { folders.all.removeAll { $0 == path } } }
                }
                Button(Language.pick("Add folder...", "Додати папку...")) {
                    if let path = BuilderFolders.choose() { folders.all = BuilderFolders.adding(path, to: folders.all) }
                }
                .help(tip("A second Claude Code agent for longer work, only in these folders. The project's own hooks and rules apply: add only folders you trust.", "Другий агент Claude Code для довших завдань, лише в цих папках. Діють хуки й правила самого проєкту: додавайте лише папки, яким довіряєте."))
                Picker(Language.pick("Model", "Модель"), selection: $builderModel) {
                    Text("Sonnet").tag("sonnet")
                    Text("Opus").tag("opus")
                    Text("Fable").tag("fable")
                }
                .pickerStyle(.segmented)
                advisorPicker($builderAdvisor, main: builderModel,
                              tip("A stronger model the builder may consult when it chooses, for a plan or a hard bug. Each time it reads the whole task so far at that model's rates, against your plan. From its next task on.",
                                  "Сильніша модель, з якою будівельник може радитися, коли сам вирішить: про план чи складну помилку. Щоразу вона читає все завдання за цінами цієї моделі, з вашого плану. З наступного завдання."))
                ForEach(model.builds) { build in
                    LabeledContent(model.buildStatus(now: Date(), taskId: build.id)) { Button(Language.pick("Stop", "Зупинити")) { model.stopBuild(build.id) } }
                }
            }
            LabeledContent(Language.pick("Claude Code companion", "Супутник Claude Code")) {
                Button(hooks.installed ? Language.pick("Remove", "Прибрати") : Language.pick("Install", "Установити")) { hooks.run(hooks.installed ? "remove" : "install") }.disabled(hooks.working)
            }
            .help(tip("Says when another Claude Code session waits for you or finishes. Install adds three hooks to ~/.claude/settings.json.", "Каже, коли інша сесія Claude Code чекає на вас або завершує роботу. «Установити» додає три хуки в ~/.claude/settings.json."))
            .onAppear { hooks.run("status") }
            if !hooks.problem.isEmpty { status(hooks.problem, problem: true) }
            Group { subhead(Language.pick("Health", "Стан"))
                TimelineView(.periodic(from: .now, by: 2)) { _ in
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(model.health, id: \.0) { row in LabeledContent(row.0) { Text(verbatim: row.1).foregroundStyle(.secondary).lineLimit(2) } }
                    }
                }
                Button(Language.pick("Show logs", "Показати журнали")) {
                    NSWorkspace.shared.activateFileViewerSelecting([Setup.log("ears.log")])
                }
                Toggle(Language.pick("Debug log", "Журнал налагодження"), isOn: $debug)
                    .help(tip("Kinds of requests, tools, tokens and times; never what was said.", "Види запитів, інструменти, токени й час; ніколи не сказане."))
                if FileManager.default.fileExists(atPath: UsageLog.standard.file.path) {
                    UsageReportButton(sharing: model.presenting)
                    Button(Language.pick("Show the debug log", "Показати журнал налагодження")) { NSWorkspace.shared.activateFileViewerSelecting([UsageLog.standard.file]) }
                }
            }
        }
    }
}
