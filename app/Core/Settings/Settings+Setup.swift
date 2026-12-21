// The Setup category of the Settings tab: the first choices, where things are.
import SwiftUI

extension SettingsView {
    // Setup: the first choices, where things are; right after the language, and open at a first launch.
    @ViewBuilder var setupChoices: some View {
        category("Setup", "Початкове налаштування", key: "setup") {
            LabeledContent(Language.pick("Buddy’s personal folder", "Особиста тека Buddy")) {
                Button(Language.pick("Show in Finder", "Показати у Finder")) { NSWorkspace.shared.open(Setup.profile.personal) }
            }
            .help(Setup.profile.personal.path)
            ProfileSettings()
            LabeledContent(Language.pick("Notes folder", "Тека нотаток")) {
                Button(Setup.shorten(Setup.notesFolder)) { if let chosen = pickFolder() { change("vault", Setup.shorten(chosen)) } }
            }
            .help(Setup.isVault ? tip("An Obsidian vault: notes, memory, the stickers, and the Obsidian tools. Click to choose another.", "Сховище Obsidian: нотатки, пам'ять, стікери та інструменти Obsidian. Клацніть, щоб вибрати інше.")
                                : tip("A plain folder: notes, memory and the stickers as Markdown files. Choose an Obsidian vault to also get its links and skills.", "Звичайна тека: нотатки, пам'ять і стікери як файли Markdown. Виберіть сховище Obsidian, щоб мати ще й посилання та навички."))
            fold("Archive", "Архів", key: "archive") { ArchiveSettings(model: model) }
            fold("Read without asking", "Читати без запиту", key: "readable") {
                ForEach(Setup.strings("readable"), id: \.self) { folder in
                    LabeledContent(folder) { Button(Language.pick("Remove", "Прибрати")) { change("readable", Setup.strings("readable").filter { $0 != folder }) } }
                }
                Button(Language.pick("Add a folder...", "Додати теку...")) {
                    if let chosen = pickFolder(), chosen != Setup.home, !Setup.strings("readable").contains(Setup.shorten(chosen)) { change("readable", Setup.strings("readable") + [Setup.shorten(chosen)]) }
                }
                .help(tip("The notes folder and these are read freely; a file anywhere else asks with a card. Credential folders stay closed whatever is listed.", "Теку нотаток і ці теки можна читати вільно; файл деінде потребує картки. Теки з обліковими даними закриті завжди."))
            }
            LabeledContent(Language.pick("Settings file", "Файл налаштувань")) { Button(Language.pick("Show", "Показати")) { reveal(Setup.userFile) } }
                .help(tip("Changes there start a new conversation.", "Зміни там починають нову розмову."))
            if Setup.userFileBroken {
                status(Language.pick("The settings file can't be read, so the assistant can't start and changes here aren't saved: correct it (Show).",
                                     "Файл налаштувань не читається, тож помічник не може запуститися, а зміни тут не зберігаються: виправте його («Показати»)."), problem: true)
            } else if setupFile.unwritable {
                status(Language.pick("The settings file can't be written, so nothing was changed.",
                                     "Файл налаштувань не вдається записати, тож нічого не змінено."), problem: true)
            }
            LabeledContent(Language.pick("My own rules for the assistant", "Мої правила для помічника")) { Button(Language.pick("Edit", "Редагувати")) { editInstructions() } }
                .help(tip("Changes there start a new conversation.", "Зміни там починають нову розмову."))
        }
    }
}
