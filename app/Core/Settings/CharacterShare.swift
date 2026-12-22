import SwiftUI
import UniformTypeIdentifiers

struct CharacterShare: View {
    let id: String
    private final class Activity: ObservableObject { @Published var saving = false }
    @StateObject private var activity = Activity()

    var body: some View {
        Button(Language.pick("Share character…", "Поділитися персонажем…")) { save() }
            .disabled(activity.saving)
            .help(Language.pick("Save a ZIP without your personal settings or memory.", "Зберегти ZIP без ваших налаштувань і пам’яті."))
    }

    @MainActor private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.nameFieldStringValue = id + ".buddy.zip"
        let original = NSButton(checkboxWithTitle: Language.pick(
            "Include the original names, body and personality from character.md",
            "Додати початкові імена, опис тіла й характер із character.md"), target: nil, action: nil)
        original.sizeToFit()
        panel.accessoryView = original
        panel.message = Language.pick(
            "Includes the character ID, drawing and animation scripts, built-in outfits and licenses. Check your scripts and any original description you include for personal details. Your notes, personality edits and voice settings stay private.",
            "Архів містить ідентифікатор персонажа, код малювання й анімацій, вбудоване вбрання та ліцензії. Перед надсиланням перевірте власний код і доданий опис на особисті дані. Нотатки, зміни характеру й налаштування голосу залишаться приватними.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let includeOriginal = original.state == .on
        activity.saving = true
        Task { [id] in
            defer { activity.saving = false }
            do {
                try await Task.detached(priority: .userInitiated) { try Self.write(id, to: url, includeOriginal: includeOriginal) }.value
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                let alert = NSAlert(error: error)
                alert.messageText = Language.pick("Couldn’t save the character archive", "Не вдалося зберегти архів персонажа")
                alert.runModal()
            }
        }
    }

    nonisolated static func write(_ id: String, to url: URL, includeOriginal: Bool = false) throws {
        guard let node = Setup.program("node", key: "node"), let dir = Setup.helperFolder else {
            throw Failure(Language.pick("Node isn't found: see the install guide.", "Node не знайдено: див. інструкцію зі встановлення."))
        }
        let task = Process(), output = Pipe()
        task.executableURL = URL(fileURLWithPath: node)
        task.arguments = [dir + "/share.mjs", id]
        if includeOriginal { task.arguments?.append("--original") }
        var env = ProcessInfo.processInfo.environment
        env["CA_USER_FOLDER"] = Setup.userFolder.path
        task.environment = env
        task.standardError = FileHandle.nullDevice
        task.standardOutput = output
        try task.run()
        let archive = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationStatus == 0, archive.starts(with: [0x50, 0x4b, 3, 4]) else {
            throw Failure(Language.pick("Check for missing or linked character files.", "Перевірте, чи немає відсутніх файлів або посилань у папці персонажа."))
        }
        try archive.write(to: url, options: .atomic)
    }
}
