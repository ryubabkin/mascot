// The Character page: the character and its preview, its name and personality, the holidays it dresses for, its scenes and clothes.
import SwiftUI

extension SettingsView {
    @ViewBuilder var characterPage: some View {
        Section {
            HStack {
                Picker(Language.pick("Character", "Персонаж"), selection: $characterPack) {
                    ForEach(CharacterPack.all) { Text($0.shown).tag($0.id) }
                }
                .id(language)      // its labels in the language chosen
                .onChange(of: characterPack) { saveName(); who.load(); model.characterChanged() }      // its own names and voices come back with it; it says hello in it
                .onAppear { CharacterPack.reload() }      // a character made since shows at once
                TimelineView(.periodic(from: .now, by: 1.0 / 8)) { t in      // a preview of the chosen one, alive
                    // Drawn by the helper from the character's scripts, so it shows once it is the chosen one.
                    FilmView(shapes: CharacterPack.chosen.id == characterPack ? model.filmShapes(for: .idle, at: t.date) : [], spare: 0)
                        .scaleEffect(0.45).frame(width: 80, height: 80)
                }
            }
            Toggle(Language.pick("Eyes follow the pointer", "Очі стежать за вказівником"), isOn: $eyesFollow)
            // The name in the language chosen above; the other language's name keeps its own setting.
            Group {
                // A field of its own for each character, so nothing typed for one is left in it for another.
                // Saved on Return, and when the field is left (another field, the character picker, closing Settings).
                if Language.isUkrainian { TextField("Ім'я", text: $who.nameUk, onEditingChanged: { if !$0 { saveName() } }).onSubmit { saveName() } }
                else { TextField("Name", text: $who.name, onEditingChanged: { if !$0 { saveName() } }).onSubmit { saveName() } }
            }
            .id(who.id)
            // Sent when typing is done (Return, or leaving Settings), not on each key: a new name starts a new conversation.
            .onDisappear { saveName() }
        }
        Section {
            VStack(alignment: .leading) {
                Text(Language.pick("How it talks and behaves.", "Як він говорить і поводиться."))
                    .font(.callout).foregroundStyle(.secondary)
                TextEditor(text: Binding(get: { who.text }, set: { who.text = String($0.prefix(CharacterText.temperamentLimit)) }))
                    .font(.callout).frame(maxWidth: .infinity, minHeight: 80, maxHeight: 140)
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.3)))
                HStack {
                    Spacer()
                    Button(Language.pick("Reset personality", "Відновити характер")) {
                        saveWho { $0.temperament = "" }; who.load(); model.sendPersona()
                    }.disabled(!who.edited)
                    Button(Language.pick("Save", "Зберегти")) {
                        saveWho { $0.temperament = who.text }; who.load(); model.sendPersona()
                    }.disabled(who.text == who.saved)
                }
            }
        } header: { Text(Language.pick("Personality", "Характер")) }
        // Holiday calendars: the names of today's all-day events in the ticked ones go to its looks.
        Section {
            let calendars = model.macTools.eventCalendars()
            if calendars.isEmpty { status(Language.pick("Needs access to Calendars.", "Потрібен доступ до Календарів.")) }
            ForEach(calendars, id: \.id) { c in
                Toggle(isOn: Binding(get: { Model.holidayCalendars.contains(c.id) }, set: { on in
                    var ids = Model.holidayCalendars; if on { ids.insert(c.id) } else { ids.remove(c.id) }
                    holidayCalendars = ids.sorted().joined(separator: "\n")
                })) { Text(verbatim: c.account.isEmpty ? c.title : "\(c.title) (\(c.account))") }
            }
        } header: { Text(Language.pick("Holiday calendars", "Календарі свят")) }
        footer: { status(Language.pick("Claude sees the names of today's all-day events in these calendars.", "Claude бачить назви сьогоднішніх подій на весь день із цих календарів.")) }
        scenesSections
        Section { CharacterShare(id: characterPack) }
    }
}
