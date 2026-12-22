// The Advanced page: how it is doing, logs and usage, backups, the settings file.
import SwiftUI

extension SettingsView {
    @ViewBuilder var advancedPage: some View {
        Section {
            TimelineView(.periodic(from: .now, by: 2)) { _ in
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(statusRows, id: \.0) { row in LabeledContent(row.0) { Text(verbatim: row.1).foregroundStyle(.secondary).lineLimit(2) } }
                }
            }
            if !model.presenting && !model.sharedHolds {
                fold("Recent background checks · \(model.lookHealth.recent.count)", "Останні фонові перевірки · \(model.lookHealth.recent.count)", key: "newsLooks") {
                    ForEach(model.lookHealth.recent) { item in Text(verbatim: "\(queueTime(item.at)) · \(queueLabel(item.outcome))") }
                }
            }
        } header: { Text(Language.pick("Status", "Стан")) }
        Section {
            Toggle(isOn: $debug) {
                label(Language.pick("Debug log", "Журнал налагодження"), Language.pick("Kinds of requests, tokens and times. Never what was said.", "Види запитів, токени й час. Ніколи не сказане."))
            }
            HStack {
                Button(Language.pick("Show logs", "Показати журнали")) {
                    NSWorkspace.shared.activateFileViewerSelecting([Setup.log("ears.log"), UsageLog.standard.file].filter { FileManager.default.fileExists(atPath: $0.path) })
                }
                if FileManager.default.fileExists(atPath: UsageLog.standard.file.path) { UsageReportButton(sharing: model.presenting) }
            }
        } header: { Text(Language.pick("Logs and usage", "Журнали й використання")) }
        ProfileSettings()
        Section {
            LabeledContent {
                Button(Language.pick("Show", "Показати")) { reveal(Setup.userFile) }
            } label: {
                label(Language.pick("Settings file", "Файл налаштувань"), Language.pick("Changing it starts a new conversation.", "Після зміни почнеться нова розмова."))
            }
            setupProblem
            LabeledContent(Language.pick("Personal folder", "Особиста папка")) {
                Button(Language.pick("Show", "Показати")) { NSWorkspace.shared.open(Setup.profile.personal) }
            }
        }
    }
    // What is only read, never chosen: the conversation's size and model first, then the app's health.
    private var statusRows: [(String, String)] {
        let since = model.summarised.isEmpty ? (model.startedFresh.isEmpty ? "" : Language.pick(", started ", ", почато ") + model.startedFresh)
                                             : Language.pick(", summarised ", ", стиснуто ") + model.summarised
        return [(Language.pick("Conversation size", "Розмір розмови"), model.contextUse.isEmpty ? "–" : model.contextUse + since),
                (Language.pick("Model", "Модель"), model.modelName.isEmpty ? Language.pick("shown after the first reply", "з’явиться після першої відповіді") : model.modelName)]
            + (model.serverState.isEmpty ? [] : [(Language.pick("Local server", "Локальний сервер"), model.serverState)]) + model.health
    }
}
