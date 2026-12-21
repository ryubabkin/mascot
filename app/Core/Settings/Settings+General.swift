// The General category of the Settings tab: the engine, the conversation, the app itself.
import SwiftUI

extension SettingsView {
    // The engine, the conversation, the app itself.
    @ViewBuilder var general: some View {
        category("General", "Загальне", key: "general") {
            fold("Presentation", "Презентація", key: "slides") { SlideSettings(model:model) }
            fold("Personal time", "Особистий час", key: "timeTotals") { TimeSettings(model: model) }
            fold("Local captions", "Локальні субтитри", key: "clipCaptions") { CaptionSettings(model: model) }
            Picker(Language.pick("Model", "Модель"), selection: $conversationModel) {
                Text("Haiku").tag("haiku"); Text("Sonnet").tag("sonnet"); Text("Opus").tag("opus")
            }
            .pickerStyle(.segmented)
            .onChange(of: conversationModel) { _, new in model.send(["type": "model", "model": new]) }
            .help(tip("For the conversation, from your next request on, in the same conversation. Haiku is the quickest and cheapest; Sonnet and Opus think more, take longer and use more of your plan.", "Для розмови, з наступного запиту, у тій самій розмові. Haiku найшвидша й найдешевша; Sonnet і Opus думають більше, довше відповідають і більше витрачають з вашого плану."))
            advisorPicker($conversationAdvisor, main: conversationModel,
                          tip("A stronger model the conversation may consult when it chooses. Each time it reads the whole conversation at that model's rates, against your plan, and a spoken reply waits a few seconds. From your next request on.",
                              "Сильніша модель, з якою розмова може радитися, коли сама вирішить. Щоразу вона читає всю розмову за цінами цієї моделі, з вашого плану, а голосова відповідь чекає кілька секунд. З наступного запиту."))
                .onChange(of: conversationAdvisor) { _, new in model.send(["type": "advisor", "model": new]) }
                .disabled(model.engine == "local")
            if Setup.hasLocalModel {
                Picker(Language.pick("Claude runs", "Claude працює"), selection: Binding(get: { model.engine }, set: { model.use($0) })) {
                    Text(Language.pick("Cloud", "Хмара")).tag("cloud")
                    Text(Language.pick("Local", "Локальний")).tag("local")
                }
                .pickerStyle(.segmented).disabled(model.busy)
                .help(tip("A local model is set under \"local\" in the settings file (Setup).", "Локальна модель задається в розділі \"local\" файлу налаштувань (Початкове налаштування)."))
            }
            if !model.serverState.isEmpty { LabeledContent(Language.pick("Local server", "Локальний сервер")) { Text(model.serverState).foregroundStyle(.secondary) } }
            LabeledContent(Language.pick("Context", "Контекст")) { Text(model.contextUse.isEmpty ? "—" : model.contextUse).foregroundStyle(.secondary) }
                .help(tip("How full this conversation is\(model.summarised.isEmpty ? "" : "; summarised " + model.summarised)\(model.startedFresh.isEmpty ? "" : "; started " + model.startedFresh). The model: \(model.modelName.isEmpty ? "shown after the first reply" : model.modelName).",
                          "Наскільки заповнена розмова\(model.summarised.isEmpty ? "" : "; стиснуто " + model.summarised)\(model.startedFresh.isEmpty ? "" : "; почато " + model.startedFresh). Модель: \(model.modelName.isEmpty ? "з'явиться після першої відповіді" : model.modelName)."))
            Button(Language.pick("Start a new conversation", "Почати нову розмову")) { model.newChat() }.disabled(model.busy)
                .help(tip("Otherwise the conversation goes on, also after a restart, and is compacted when it grows.", "Інакше розмова триває, також після перезапуску, і стискається, коли росте."))
            Toggle(Language.pick("Start when I log in", "Запускати під час входу"), isOn: Binding(get: { model.startsAtLogin }, set: { model.setStartsAtLogin($0) }))
            if !model.loginNote.isEmpty { status(model.loginNote) }
            HStack {
                Button(Language.pick("Quit \(Persona.name)", "Закрити: \(Persona.nameUk)")) { NSApp.terminate(nil) }
                // Opened again from where it runs, once this copy has quit (a permission granted in System Settings needs it).
                Button(Language.pick("Restart \(Persona.name)", "Перезапустити: \(Persona.nameUk)")) {
                    let again = Process()
                    again.executableURL = URL(fileURLWithPath: "/bin/sh")
                    again.arguments = ["-c", "while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.2; done; open \"$0\"", Bundle.main.bundlePath]
                    try? again.run()
                    NSApp.terminate(nil)
                }
            }
        }
    }
}
