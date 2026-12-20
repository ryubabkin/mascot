import SwiftUI

struct ProfileSettings: View {
    final class Form: ObservableObject {
        @Published var busy = false
        @Published var note = ""
        @Published var size = ""
        @Published var pending = Setup.profile.exists(Setup.profile.pending)
        @Published var confirmClear = false
    }
    @StateObject private var form = Form()
    private let profile = Setup.profile
    private func measure() {
        let folder = Setup.filmFolder
        Task {
            let bytes = await Task.detached(priority:.utility) {
                let files = (try? FileManager.default.contentsOfDirectory(at:folder, includingPropertiesForKeys:[.fileAllocatedSizeKey])) ?? []
                return files.reduce(Int64(0)) { sum, item in
                    sum + Int64((try? item.resourceValues(forKeys:[.fileAllocatedSizeKey]).fileAllocatedSize) ?? 0)
                }
            }.value
            form.size = ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)
        }
    }
    private func pick() -> URL? {
        let chooser = NSOpenPanel()
        chooser.canChooseDirectories = true; chooser.canChooseFiles = false
        chooser.canCreateDirectories = true
        return chooser.runModal() == .OK ? chooser.url : nil
    }
    private func perform(_ work: @escaping @Sendable () throws -> URL?) {
        form.busy = true; form.note = ""
        Task {
            defer { form.busy = false; form.pending = profile.exists(profile.pending); measure() }
            do {
                if let folder = try await Task.detached(priority:.utility, operation:work).value {
                    NSWorkspace.shared.activateFileViewerSelecting([folder])
                }
            } catch { form.note = error.localizedDescription }
        }
    }
    private func restore(_ selection: Profile.Restore = .all) {
        guard let file = pick() else { return }
        let alert = NSAlert()
        alert.messageText = Language.pick("Restore on the next launch?", "Відновити під час наступного запуску?")
        alert.informativeText = (selection.paths.isEmpty ? "Personal" : selection.paths.joined(separator:", ")) + "\n" + Language.pick("Only use a trusted Buddy export. Your current data will be backed up before replacement. Your external notes folder stays unchanged.", "Вибирайте лише надійні копії Buddy. Перед заміною поточні дані буде збережено. Зовнішня тека нотаток залишиться без змін.")
        alert.addButton(withTitle:Language.pick("Cancel","Скасувати"))
        alert.addButton(withTitle:Language.pick("Restore","Відновити"))
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        let profile = profile
        perform { try profile.stage(file, selection:selection); return nil }
    }
    var body: some View {
        let p = profile
        DisclosureGroup(Language.pick("Storage and recovery","Сховище та відновлення")) {
            VStack(alignment:.leading,spacing:8) {
                Text(Language.pick("Personal backups include characters, customizations, scenes, memory and instructions. They exclude accounts, models and your external notes folder.", "Особиста копія містить персонажів, їхні налаштування, сцени, пам’ять та інструкції. Облікові записи, моделі та зовнішня тека нотаток до неї не входять.")).font(.callout)
                HStack {
                    Button(Language.pick("Back up now","Зберегти копію")) { perform { try p.export(to:p.backups) } }
                    Button(Language.pick("Export…","Експортувати…")) { if let folder = pick() { perform { try p.export(to:folder) } } }
                    Button(Language.pick("Backups","Копії")) { NSWorkspace.shared.open(p.backups) }
                }
                if form.pending {
                    Text(Language.pick("Restore scheduled for the next launch.","Відновлення під час наступного запуску."))
                    Button(Language.pick("Cancel restore","Скасувати відновлення")) {
                        perform { try FileManager.default.moveItem(at:p.pending,to:p.backups.appendingPathComponent("Cancelled-" + UUID().uuidString)); return nil }
                    }
                } else {
                    HStack {
                        Button(Language.pick("Import profile…","Імпортувати профіль…")) { restore() }
                        Menu(Language.pick("Restore only…","Відновити лише…")) {
                            Button(Language.pick("Current character","Поточного персонажа")) { restore(.character(CharacterText.chosenId)) }
                            Button(Language.pick("Character preferences","Налаштування персонажа")) { restore(.preferences(CharacterText.chosenId)) }
                            Button(Language.pick("Memory","Пам’ять")) { restore(.memory) }
                        }
                    }
                }
                HStack {
                    Text(Language.pick("Animation cache","Кеш анімацій") + " " + form.size)
                    Button(Language.pick("Clear cache","Очистити кеш")) { form.confirmClear = true }
                        .confirmationDialog(Language.pick("Rebuild cached animations as needed?", "Перестворювати кеш анімацій за потреби?"),isPresented:$form.confirmClear) {
                            Button(Language.pick("Clear cache","Очистити кеш"),role:.destructive) {
                                let folder = Setup.filmFolder
                                perform { try FilmCache.io.sync { if p.exists(folder) { _ = try FilmCache.trim(folder,limit:0) } }; return nil }
                            }
                        }
                }
                if form.busy { ProgressView().controlSize(.small) }
                if !form.note.isEmpty { Text(form.note).foregroundStyle(.red) }
            }.disabled(form.busy).onAppear { measure() }
        }
    }
}
