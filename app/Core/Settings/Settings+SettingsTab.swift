// The Settings tab: what macOS must still allow, the language, then the categories (Setup, General, the character, Features, Advanced).
import SwiftUI

extension SettingsView {
    // What macOS must still allow, first: shown only while something is missing.
    @ViewBuilder private var permissionList: some View {
        if !permissions.missing.isEmpty {
            Section {
                ForEach(permissions.missing, id: \.self) { p in
                    LabeledContent { Button(Language.pick("Allow", "Дозволити")) { permissions.ask(p) } } label: { Text(p.name); Text(p.why) }
                }
            } header: { Text(Language.pick("macOS must allow", "macOS має дозволити")).font(.headline) }
        }
    }

    var settingsTab: some View {
        SwiftUI.Form {
            permissionList
            // The language first: everything below follows it, and the names shown depend on it.
            Section {
                Picker(Language.pick("Language", "Мова"), selection: Binding(get: { Language.code }, set: { model.setLanguage($0) })) {
                    Text("English").tag("en")
                    Text("Українська").tag("uk")
                }
                .pickerStyle(.segmented)
                .help(tip("The language of replies and of the app. Without Whisper it is also the only language heard.", "Мова відповідей і програми. Без Whisper — також єдина мова, яку він чує."))
            }
            setupChoices
            general
            character
            features
            advanced
        }
        .formStyle(.grouped)
        .modifier(Fitted())
    }
}
