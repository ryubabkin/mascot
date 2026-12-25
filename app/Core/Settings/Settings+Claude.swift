// The Claude page: the conversation's model, and the builder.
import SwiftUI

extension SettingsView {
    @ViewBuilder var claudePage: some View {
        Section {
            Picker(selection: $conversationModel) {
                Text("Haiku").tag("haiku"); Text("Sonnet").tag("sonnet"); Text("Opus").tag("opus")
            } label: {
                label(Language.pick("Model", "Модель"), Language.pick("Haiku is the fastest. Opus thinks longest and uses the most of your plan.", "Haiku найшвидша. Opus думає найдовше й витрачає найбільше з вашого плану."))
            }
            .pickerStyle(.segmented)
            .onChange(of: conversationModel) { _, new in model.send(["type": "model", "model": new]) }
            if Setup.hasLocalModel {
                Picker(Language.pick("Claude runs", "Claude працює"), selection: Binding(get: { model.engine }, set: { model.use($0) })) {
                    Text(Language.pick("In the cloud", "У хмарі")).tag("cloud")
                    Text(Language.pick("On this Mac", "На цьому Mac")).tag("local")
                }
                .pickerStyle(.segmented).disabled(model.busy)
            }
            LabeledContent {
                Button(Language.pick("Start", "Почати")) { model.newChat() }.disabled(model.busy)
            } label: {
                label(Language.pick("New conversation", "Нова розмова"), Language.pick("Otherwise the same one goes on, also after a restart. Another character begins its own.", "Інакше триває та сама, також після перезапуску. Інший персонаж починає свою."))
            }
            advisorPicker($conversationAdvisor, main: conversationModel, fold: "conversationMore")
                .onChange(of: conversationAdvisor) { _, new in model.send(["type": "advisor", "model": new]) }
                .disabled(model.engine == "local")
        } header: { Text(Language.pick("Conversation", "Розмова")) }
        Section {
            LabeledContent {
                Button(Language.pick("Add a folder…", "Додати папку…")) {
                    if let path = BuilderFolders.choose() { folders.all = BuilderFolders.adding(path, to: folders.all) }
                }
            } label: {
                label(Language.pick("Builder folders", "Папки будівельника"), Language.pick("The builder can change files here. Add only folders you trust.", "Будівельник може змінювати тут файли. Додавайте лише папки, яким довіряєте."))
            }
            ForEach(folders.all, id: \.self) { path in
                LabeledContent((path as NSString).abbreviatingWithTildeInPath) { Button(Language.pick("Remove", "Прибрати")) { folders.all.removeAll { $0 == path } } }
            }
            ForEach(model.builds) { build in
                LabeledContent(model.buildStatus(now: Date(), taskId: build.id)) { Button(Language.pick("Stop", "Зупинити")) { model.stopBuild(build.id) } }
            }
            Picker(selection: $builderModel) {
                Text("Sonnet").tag("sonnet")
                Text("Opus").tag("opus")
                Text("Fable").tag("fable")
            } label: {
                label(Language.pick("Model", "Модель"), Language.pick("Also draws new scenes.", "Також малює нові сцени."))
            }
            .pickerStyle(.segmented)
            advisorPicker($builderAdvisor, main: builderModel, fold: "builderMore")
        } header: { Text(Language.pick("Builder", "Будівельник")) }
    }
}
