// The Voice page: how it is called, how it hears, how it speaks, and your words for speech.
import SwiftUI

extension SettingsView {
    @ViewBuilder var voicePage: some View {
        Section {
            Picker(selection: $callKey) {
                ForEach(CallKey.allCases, id: \.rawValue) { Text($0.name).tag($0.rawValue) }
            } label: {
                label(Language.pick("Call key", "Клавіша виклику"), Language.pick("Hold and speak, let go to send. Add Space to type.", "Утримуйте й говоріть, відпустіть, щоб надіслати. З Пробілом можна писати."))
            }
            Toggle(isOn: Binding(get: { model.wakeEnabled }, set: { model.setWake($0) })) {
                label(Language.pick("Always listen for \"Hey \(Persona.name)\"", "Завжди чекати на «\(Persona.nameUk)»"),
                      Language.pick("Keeps the microphone on. Bluetooth headphones drop to call quality.", "Мікрофон завжди ввімкнений. Bluetooth-навушники звучатимуть гірше, як під час дзвінка."))
            }
            // Without it the microphone closes after each request anyway.
            if model.wakeEnabled {
                Picker(Language.pick("Wait for a follow-up", "Чекати на продовження"), selection: $followUp) {
                    ForEach([10, 30, 60, 120, 300], id: \.self) { Text($0 < 60 ? Language.pick("\($0) seconds", "\($0) с") : Language.pick("\($0 / 60) min", "\($0 / 60) хв")).tag($0) }
                }
            }
        } header: { Text(Language.pick("Calling", "Виклик")) }
        Section {
            // The voice is the character's; a newly chosen one says a few words (voiceChoice).
            if Language.isUkrainian {
                Picker("Голос", selection: voiceChoice("voiceUk")) {
                    ForEach(Speaker.supertonicVoices, id: \.self) { name in
                        Text("Supertonic \(name)").tag(name == "F2" ? "" : "supertonic:" + name)
                    }
                    if Speaker.holosInstalled {
                        Divider()
                        ForEach(Speaker.holosVoices, id: \.self) { name in
                            Text(Speaker.holosLabel(name)).tag("holos:" + name)
                        }
                    }
                    Divider()
                    Text("Apple Lesya").tag("apple")
                }
            } else {
                Picker("Voice", selection: voiceChoice("voice")) {
                    ForEach(Speaker.kokoroVoices, id: \.self) { name in
                        Text("Kokoro \(name)").tag(name == "af_heart" ? "" : "kokoro:" + name)
                    }
                    Divider()
                    ForEach(Speaker.voices, id: \.identifier) { v in
                        Text("Apple \(v.name) (\(v.language))" + (v.quality == .default ? "" : v.quality == .premium ? " premium" : " enhanced")).tag(v.identifier)
                    }
                }
            }
            Picker(Language.pick("Speed", "Швидкість"), selection: Binding(get: { Speaker.speed }, set: { v in Speaker.setSpeed(v, of: CharacterText.chosenId); who.load(keepingDraft: true) })) {
                ForEach([0.9, 1.0, 1.1, 1.2, 1.3, 1.4], id: \.self) { v in Text(v == 1.0 ? Language.pick("Normal", "Звичайна") : String(format: "%.1f×", v)).tag(v) }
            }
            Toggle(Language.pick("Speak replies to typed requests", "Озвучувати відповіді на написані запити"), isOn: $speakTyped)
        } header: { Text(Language.pick("Speaking", "Мовлення")) }
        VocabularyEditor(book: model.wordBook, model: model)
    }
}
