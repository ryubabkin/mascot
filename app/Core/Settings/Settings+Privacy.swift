// The Privacy page: what it may read, see and hear, what goes to others, and what it does without asking.
import SwiftUI

extension SettingsView {
    @ViewBuilder var privacyPage: some View {
        Section {
            LabeledContent {
                Button(Language.pick("Add a folder…", "Додати папку…")) {
                    if let chosen = pickFolder(), chosen != Setup.home, !Setup.strings("readable").contains(Setup.shorten(chosen)) { change("readable", Setup.strings("readable") + [Setup.shorten(chosen)]) }
                }
            } label: {
                label(Language.pick("Folders Claude can read", "Папки, які Claude може читати"), Language.pick("Files anywhere else need your click.", "Для інших файлів потрібен ваш дозвіл."))
            }
            ForEach(Setup.strings("readable"), id: \.self) { folder in
                LabeledContent(folder) { Button(Language.pick("Remove", "Прибрати")) { change("readable", Setup.strings("readable").filter { $0 != folder }) } }
            }
            setupProblem
        }
        ArchiveSettings(model: model)
        Section {
            Toggle(isOn: Binding(get: { boardReminders != "off" }, set: { boardReminders = $0 ? "on" : "off" })) {
                label(Language.pick("Let Claude see sticker titles", "Показувати Claude назви стікерів"), Language.pick("Needed for reminders about them.", "Потрібно, щоб він про них нагадував."))
            }
            LabeledContent(Language.pick("Stickers are on another desktop?", "Стікери на іншому робочому столі?")) {
                Button(Language.pick("Bring them here", "Перенести сюди")) { NotificationCenter.default.post(name: .boardHere, object: nil) }
            }
        } header: { Text(Language.pick("Stickers", "Стікери")) }
        Section {
            Toggle(isOn: $screenshotOffers) {
                label(Language.pick("Offer help with new screenshots", "Пропонувати допомогу з новими знімками екрана"), Language.pick("Sent only if you accept.", "Надсилаються лише з вашої згоди."))
            }
            Toggle(isOn: Binding(get: { hearMac }, set: { hearMac = $0; model.macSound.set(on: $0); model.send(["type": "hears", "on": $0]) })) {
                label(Language.pick("Hear what the Mac plays when I ask", "Слухати звук Mac, коли я прошу"),
                      Language.pick("Keeps the last 30 seconds in memory. Claude gets only the words.", "Останні 30 секунд є лише в оперативній пам’яті. Claude отримує тільки слова."))
            }
            Toggle(isOn: Binding(get: { peekAtScreen }, set: { peekAtScreen = $0; if $0 { ScreenLook.ask() } })) {
                label(Language.pick("Hide behind lines on the screen", "Ховатися за лініями на екрані"),
                      Language.pick("In hide and seek. Takes pictures only during the game. Never saved or sent.", "У хованках. Знімає екран лише під час гри. Нічого не зберігає й не надсилає."))
            }
            // Apps never pictured: left out of every look, their controls never read, their sound never kept.
            fold("Apps it never sees or hears · \(privateApps.list.count)", "Програми, яких він не бачить і не чує · \(privateApps.list.count)", key: "privateApps") {
                ForEach(privateApps.list, id: \.self) { id in
                    LabeledContent { Button(Language.pick("Remove", "Прибрати")) { privateApps.save(privateApps.list.filter { $0 != id }) } } label: { Text(verbatim: PrivateApps.name(id)) }
                }
                Menu(Language.pick("Add an open app", "Додати відкриту програму")) {
                    ForEach(PrivateApps.running(except: privateApps.list), id: \.id) { app in
                        Button { privateApps.save(privateApps.list + [app.id]) } label: { Text(verbatim: app.name) }
                    }
                }
            }
        } header: { Text(Language.pick("Screen and sound", "Екран і звук")) }
        // The judge: off by default; the key lives in the Keychain and goes only to TypeSafe.
        Section {
            Toggle(isOn: Binding(get: { judge && judgeForm.saved || judgeForm.asking }, set: { switchJudge($0) })) {
                label(Language.pick("Quick actions with TypeSafe", "Швидкі дії через TypeSafe"),
                      Language.pick("Sends TypeSafe the words of short requests, and the app's name when you select text. Never files or the text itself.",
                                    "Надсилає TypeSafe слова коротких запитів і назву програми, де ви виділили текст. Файли й сам текст не надсилає."))
            }
            if judgeForm.asking {
                SecureField(Language.pick("TypeSafe key", "Ключ TypeSafe"), text: $judgeForm.key).onSubmit { saveJudgeKey() }
                Button(Language.pick("Save key", "Зберегти ключ")) { saveJudgeKey() }.disabled(judgeForm.key.isEmpty)
                status(Language.pick("Kept in your Keychain. Nothing is sent until you save it.", "Зберігається у вашій В’язці (Keychain). До збереження нічого не надсилається."))
                if judgeForm.failed { status(Language.pick("The Keychain didn't take the key. Try again.", "В’язка (Keychain) не прийняла ключ. Спробуйте ще раз."), problem: true) }
            } else if judge && judgeForm.saved {
                Toggle(isOn: $judgeFeedTitles) { label(Language.pick("Group related news", "Групувати пов’язані новини"), Language.pick("Sends headlines to TypeSafe.", "Надсилає заголовки до TypeSafe.")) }
            } else if judgeForm.saved {
                LabeledContent(Language.pick("TypeSafe key", "Ключ TypeSafe")) {
                    Button(Language.pick("Delete", "Видалити")) { JudgeKey.delete(); judgeForm.saved = false; model.sendJudge() }
                }
            }
        }
        Section {
            ForEach(picks.freed, id: \.self) { tool in
                LabeledContent(Connectors.label(tool)) { Button(Language.pick("Ask again", "Знову питати")) { picks.askAgain(tool) } }
            }
            if picks.freed.isEmpty { status(Language.pick("None. “Always” on a card adds one.", "Немає. Додає кнопка «Завжди» на картці.")) }
        } header: { Text(Language.pick("Allowed without asking", "Дозволено без запиту")) }
        footer: { privacyLink }
        .onAppear { picks.refresh() }
    }

    // One switch: on, it asks for the key first when none is kept; nothing goes to TypeSafe before that.
    func switchJudge(_ on: Bool) {
        judgeForm.failed = false
        if on, !judgeForm.saved { judgeForm.asking = true; return }
        judgeForm.asking = false; judgeForm.key = ""
        judge = on
        model.sendJudge()
    }
}
