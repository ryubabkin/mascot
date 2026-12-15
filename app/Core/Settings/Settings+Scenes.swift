// The Scenes tab: the character's scenes it made, and the things made for it to wear.
import SwiftUI

extension SettingsView {
    // The scenes it made, each with what it shows and what uses it.
    var scenesTab: some View {
        SwiftUI.Form {
            // Every scene of the chosen character that the app doesn't need: each can be taken out, and put back.
            Section {
                let pack = CharacterPack.chosen, out = CharacterPack.removed(pack.id)
                let own = pack.listed.values.filter { Mood(rawValue: $0.name) == nil && ($0.seconds > 0 || CharacterPack.shownByApp[$0.name] != nil) }.sorted { $0.name < $1.name }
                ForEach(own, id: \.name) { scene in
                    LabeledContent {
                        if out.contains(scene.name) {
                            Button(Language.pick("Put back", "Повернути")) { model.setSceneRemoved(scene.name, false) }
                        } else {
                            Button(Language.pick("Remove", "Видалити")) { model.setSceneRemoved(scene.name, true) }
                                .disabled(!CharacterPack.mayRemove(scene.name))
                        }
                    } label: {
                        Text(verbatim: scene.name)
                        Text(Self.sceneDetail(scene, removed: out.contains(scene.name)))
                    }
                }
                if own.isEmpty { status(Language.pick("Only the scenes the app needs.", "Лише сцени, потрібні застосунку.")) }
            } header: { Text(Language.pick("Default scenes", "Сцени за замовчуванням")).font(.headline) }
            footer: { status(Language.pick("The scenes the app needs for its moods are not listed and can't be removed.", "Сцени, потрібні застосунку для настроїв, тут не показано, і їх не можна видалити.")) }
            Section {
                ForEach(model.book.kept, id: \.name) { scene in
                    LabeledContent {
                        Button(Language.pick("Forget", "Забути")) { model.book.remove(scene.name); model.objectWillChange.send() }.disabled(!scene.uses.isEmpty)
                    } label: {
                        Text(scene.name)
                        Text([scene.about, scene.when == ["any"] ? "" : scene.when.joined(separator: ", "), scene.uses.isEmpty ? "" : Language.pick("for ", "для ") + scene.uses.joined(separator: ", ")].filter { !$0.isEmpty }.joined(separator: " · "))
                    }
                }
                if model.book.kept.isEmpty { status(Language.pick("None yet: it makes them as you talk.", "Поки немає: він створює їх під час розмови.")) }
            } header: { Text(Language.pick("Invented scenes", "Вигадані сцени")).font(.headline) }
            // Things to wear made at its looks (a Santa costume), kept for good until removed here; one it has on comes off.
            Section {
                let made = Model.madeWorn(CharacterPack.chosen.id)
                ForEach(made, id: \.name) { thing in
                    LabeledContent {
                        Button(Language.pick("Remove", "Видалити")) { model.removeWorn(thing.name) }
                    } label: {
                        Text(verbatim: thing.name)
                        if !thing.about.isEmpty { Text(verbatim: thing.about) }
                    }
                }
                if made.isEmpty { status(Language.pick("None yet: it makes one when it wants to wear something it doesn't have.", "Поки немає: він створює річ, коли хоче вдягти те, чого в нього немає.")) }
            } header: { Text(Language.pick("Things it made to wear", "Речі, які він створив, щоб носити")).font(.headline) }
        }
        .formStyle(.grouped)
        .modifier(Fitted())
    }

    static func sceneDetail(_ s: SceneSaid, removed: Bool) -> String {
        let used = CharacterPack.shownByApp[s.name].map { Language.pick("can't be removed: \($0.en)", "не можна видалити: \($0.uk)") } ?? ""
        let state = removed ? Language.pick("removed: it doesn't play it", "видалено: він її не показує") : ""
        return [s.about, s.when == ["any"] ? "" : s.when.joined(separator: ", "), used, state].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
