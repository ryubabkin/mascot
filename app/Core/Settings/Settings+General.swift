// The General page: what macOS must still allow, the language, notes, rules, its own spending, the app itself.
import SwiftUI

extension SettingsView {
    @ViewBuilder var generalPage: some View {
        // Shown only while something is missing.
        if !permissions.missing.isEmpty {
            Section {
                ForEach(permissions.missing, id: \.self) { p in
                    LabeledContent { Button(Language.pick("Allow", "Дозволити")) { permissions.ask(p) } } label: { label(p.name, p.why) }
                }
            } header: { Text(Language.pick("macOS must allow", "macOS має дозволити")) }
        }
        // Once, among the first choices; from then on under Privacy.
        if !ownActionsSeen {
            Section {
                ownActionSwitches
                status(ownActionsNote)
                Button(Language.pick("Done", "Готово")) { ownActionsSeen = true }
            } header: { Text(Language.pick("Allowed without asking", "Дозволено без запиту")) }
            footer: { Text(Language.pick("Later: Privacy.", "Згодом: Приватність.")) }
            .onAppear { picks.refresh() }
        }
        Section {
            Picker(selection: Binding(get: { Language.code }, set: { model.setLanguage($0) })) {
                Text("English").tag("en")
                Text("Українська").tag("uk")
            } label: {
                if Whisper.installed { Text(Language.pick("Language", "Мова")) }
                else { label(Language.pick("Language", "Мова"), Language.pick("Also the only language it understands: Whisper isn't installed.", "Також єдина мова, яку він розуміє: Whisper не встановлено.")) }
            }
            .pickerStyle(.segmented)
            Toggle(Language.pick("Start when I log in", "Запускати під час входу"), isOn: Binding(get: { model.startsAtLogin }, set: { model.setStartsAtLogin($0) }))
            if !model.loginNote.isEmpty { status(model.loginNote) }
        }
        Section {
            LabeledContent {
                Button(Setup.shorten(Setup.notesFolder)) { if let chosen = pickFolder() { change("vault", Setup.shorten(chosen)) } }
            } label: {
                label(Language.pick("Notes folder", "Папка нотаток"), Setup.isVault
                      ? Language.pick("An Obsidian vault. Changing it starts a new conversation.", "Сховище Obsidian. Після зміни почнеться нова розмова.")
                      : Language.pick("Any folder, or an Obsidian vault. Changing it starts a new conversation.", "Будь-яка папка або сховище Obsidian. Після зміни почнеться нова розмова."))
            }
            LabeledContent {
                Button(Language.pick("Edit", "Редагувати")) { editInstructions() }
            } label: {
                label(Language.pick("My rules for \(Persona.name)", "Мої правила для персонажа"), Language.pick("Changing them starts a new conversation.", "Після зміни почнеться нова розмова."))
            }
            setupProblem
        }
        Section {
            // The day's allowance for what it does by itself (bridge/allowance.mjs): spread over the hours outside quiet hours.
            Picker(selection: $dailyTokens) {
                ForEach(Model.dailyTokensChoices, id: \.self) { n in Text(Model.groupedTokens(n)).tag(n) }
            } label: {
                label(Language.pick("Daily tokens for its own activity", "Токени на день для власних справ"),
                      Language.pick("Its own checks, news searches and scenes. Your requests don't count.", "Власні перевірки, пошук новин і сцени. Ваші запити не враховуються."))
            }
            .onChange(of: dailyTokens) { model.sendAllowance() }
        }
        Section {
            HStack {
                // Opened again from where it runs, once this copy has quit (a permission granted in System Settings needs it).
                Button(Language.pick("Restart \(Persona.name)", "Перезапустити")) {
                    let again = Process()
                    again.executableURL = URL(fileURLWithPath: "/bin/sh")
                    again.arguments = ["-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done; open \"$0\"", Bundle.main.bundlePath]
                    try? again.run()
                    NSApp.terminate(nil)
                }
                Button(Language.pick("Quit \(Persona.name)", "Закрити")) { NSApp.terminate(nil) }
            }
        }
    }
}
