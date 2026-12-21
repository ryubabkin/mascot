// The Memory tab: what it has learned about the user.
import SwiftUI

extension SettingsView {
    // What it has learned, where the user can read and forget every bit of it.
    var knowsTab: some View {
        Group {
            if model.presenting {
                Text(Language.pick("Memory is hidden while sharing.", "Пам’ять приховано під час показу екрана."))
                    .padding()
            } else { memoryDetails }
        }
        .onChange(of: model.presenting) { _, on in if on { memoryForm.preview = nil } }
    }

    private var memoryDetails: some View {
        SwiftUI.Form {
            ResponseEditor(model: model)
            VocabularyEditor(book:model.wordBook, model:model)
            if model.memoryDeleteFailed {
                Text(Language.pick("Could not delete the note. Please try again.", "Не вдалося видалити нотатку. Спробуйте ще раз."))
            }
            if model.engine == "cloud" && !Notes.all.isEmpty {
                Section {
                    Button(Language.pick("Ask with saved notes…", "Запитати з нотатками…")) {
                        memoryForm.preview = MemoryPreview(turn: model.turn, lines: Notes.all)
                    }.disabled(model.busy || model.presenting)
                    // The daily tidy, now: Claude Haiku merges repeats and drops plans whose time has passed; nothing is saved
                    // until the user has seen the result.
                    Button(Language.pick("Tidy now…", "Упорядкувати зараз…")) { model.tidyMemory() }
                        .disabled(model.memoryTidy == .working || model.presenting)
                        .sheet(isPresented: Binding(get: { if case .proposed = model.memoryTidy { true } else { false } },
                                                    set: { shown in if !shown, case .proposed = model.memoryTidy { model.memoryTidy = .idle } })) {
                            if case .proposed(let before, let after) = model.memoryTidy { TidyReview(model: model, before: before, after: after) }
                        }
                    switch model.memoryTidy {
                    case .working: Text(Language.pick("Tidying…", "Упорядковую…")).foregroundStyle(.secondary)
                    case .failed(let why): Text(verbatim: why).foregroundStyle(.secondary)
                    case .saved: Text(Language.pick("Tidied notes saved.", "Упорядковані нотатки збережено.")).foregroundStyle(.secondary)
                    default: EmptyView()
                    }
                    Text(Language.pick("Local and older notes stay on this Mac unless you select them for a question.",
                                       "Локальні та старі нотатки залишаються на Mac, доки ви не виберете їх для запитання."))
                }
            }
            Section {
                // Its own notes on drawing scenes, rewritten by itself after each stroke or shake.
                let drawn = model.book.lessons.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                ForEach(drawn, id: \.self) { line in
                    LabeledContent { Button(Language.pick("Forget", "Забути")) { model.book.setLessons(drawn.filter { $0 != line }.joined(separator: "\n")); model.objectWillChange.send() } }
                        label: { Text(verbatim: line); Text(Language.pick("about its scenes", "про його сцени")) }
                }
                // Its notes about you, written when a conversation goes quiet; nothing is taken from one in which something private was read.
                let notes = Notes.all
                let legacy = Notes.legacyLines(notes)
                if !legacy.isEmpty {
                    Text(Language.pick("Legacy notes have no source folder on record. Review them here after revoking folder access.",
                                       "Для давніх нотаток не записано папку-джерело. Перегляньте їх після відкликання доступу до папки."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !notes.isEmpty {
                    Text(Language.pick("Deleting a personal note starts a new chat and cancels any offline retry. Other notes stay saved.",
                                       "Видалення особистої нотатки починає нову розмову та скасовує запит, що очікує на з’єднання. Інші нотатки залишаться."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(notes, id: \.self) { line in
                    LabeledContent { Button(Language.pick("Delete", "Видалити")) { model.deleteMemory(line) }.disabled(model.busy) }
                        label: { Text(verbatim: line); Text(legacy.contains(line) ? Language.pick("Legacy · review", "Давня · перевірити") : Language.pick("its notes about you", "його нотатки про вас")) }
                }
                // What its looks learned about how you take it: its own sentences, given back to it after a restart.
                let taken = Notes.lines(in: Notes.looks)
                ForEach(taken, id: \.self) { line in
                    LabeledContent { Button(Language.pick("Delete", "Видалити")) { Notes.delete(line, in: Notes.looks); model.objectWillChange.send() } }
                        label: { Text(verbatim: line); Text(Language.pick("how you take it", "як ви його сприймаєте")) }
                }
                // Your usual pace: counts only, learned from the past weeks; told with each request beside the numbers now.
                if !model.rhythm.empty {
                    LabeledContent { Button(Language.pick("Forget", "Забути")) { model.rhythm = Rhythm(); model.rhythmChanged(); model.objectWillChange.send() } }
                        label: { Text(verbatim: model.rhythm.summary(uk: Language.isUkrainian)); Text(Language.pick("your usual pace", "ваш звичний темп")) }
                }
                if drawn.isEmpty && notes.isEmpty && taken.isEmpty && model.rhythm.empty { status(Language.pick("Nothing yet.", "Поки що нічого.")) }
            } header: { Text(Language.pick("What it has learned", "Чого він навчився")).font(.headline) }
        }
        .sheet(item: $memoryForm.preview) { preview in
            if !model.presenting { MemoryQuestion(model: model, openedAt: preview.turn, notes: preview.lines) }
        }
        .formStyle(.grouped)
        .modifier(Fitted())
    }
}

// The question and selection live only in this sheet. A new turn invalidates both.
private struct MemoryQuestion: View {
    @ObservedObject var model: Model
    let openedAt: Int
    let notes: [String]
    @Environment(\.dismiss) private var dismiss
    final class Draft: ObservableObject {
        @Published var question = ""
        @Published var chosen = Set<String>()
    }
    @StateObject private var draft = Draft()
    private var question: String { draft.question }
    private var chosen: Set<String> { draft.chosen }
    private var ready: Bool {
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.busy &&
        model.engine == "cloud" && model.turn == openedAt && !model.presenting
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Language.pick("Ask with saved notes", "Запитати з нотатками")).font(.headline)
            TextField(Language.pick("Your question", "Ваше запитання"), text: $draft.question)
            Text(Language.pick("Only your question and checked notes go to Claude for this answer. Buddy won't add them to the conversation.",
                               "Claude отримає лише запитання й позначені нотатки для однієї відповіді. Вони не додадуться до розмови."))
            ScrollView {
                VStack(alignment: .leading) {
                    ForEach(notes, id: \.self) { line in
                        Toggle(isOn: Binding(get: { chosen.contains(line) }, set: { on in
                            if on { draft.chosen.insert(line) } else { draft.chosen.remove(line) }
                        })) { Text(verbatim: line) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Button(Language.pick("Cancel", "Скасувати")) { dismiss() }.keyboardShortcut(.cancelAction)
                if Setup.hasLocalModel {
                    Button(Language.pick("Switch to local and ask", "Перейти на Mac і запитати")) {      // the engine stays local afterwards, as Settings → General sets it
                        model.use("local")
                        if model.engine == "local" {
                            model.quiet = true
                            model.deliverRequest(question, canHold: false)
                            dismiss()
                        }
                    }.disabled(!ready || !model.attachments.isEmpty)
                }
                Spacer()
                Button(Language.pick("Without history", "Без історії")) {
                    model.askOnce(question, notes: [], openedAt: openedAt)
                    dismiss()
                }.disabled(!ready || !model.online)
                Button(Language.pick("Share once", "Поділитися раз")) {
                    model.askOnce(question, notes: notes.filter(chosen.contains), openedAt: openedAt)
                    dismiss()
                }.disabled(!ready || !model.online || chosen.isEmpty)
            }
        }.padding(20).frame(width: 600, height: 440)
        .onChange(of: model.turn) { _, _ in dismiss() }
        .onChange(of: model.engine) { _, _ in dismiss() }
        .onChange(of: model.presenting) { _, on in if on { dismiss() } }
    }
}

// The tidied notes beside what they replace: saved only with Save.
private struct TidyReview: View {
    @ObservedObject var model: Model
    let before: [String], after: [String]
    var body: some View {
        let gone = before.filter { !after.contains($0) }
        VStack(alignment: .leading, spacing: 10) {
            Text(before == after ? Language.pick("Nothing to tidy: the notes are fine as they are.", "Нічого впорядковувати: нотатки в порядку.")
                                 : Language.pick("Your notes after tidying", "Ваші нотатки після впорядкування")).font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(after, id: \.self) { Text(verbatim: "• " + $0).fixedSize(horizontal: false, vertical: true) }
                    if !gone.isEmpty {
                        Text(Language.pick("Merged or dropped", "Об’єднано або вилучено")).font(.subheadline).padding(.top, 8)
                        ForEach(gone, id: \.self) { Text(verbatim: "– " + $0).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Spacer()
                Button(Language.pick("Cancel", "Скасувати")) { model.memoryTidy = .idle }.keyboardShortcut(.cancelAction)
                Button(Language.pick("Save", "Зберегти")) { model.saveTidiedMemory() }.keyboardShortcut(.defaultAction).disabled(before == after)
            }
        }.padding().frame(width: 480, height: 400)
    }
}

struct ResponseEditor: View {
    final class Draft: ObservableObject {
        @Published var text = ""
        @Published var folder: ArchiveGrant?
        @Published var temporary = false
        @Published var id: UUID?
        func load(_ item: ResponsePreference? = nil) {
            text = item?.text ?? ""
            folder = item?.folder
            temporary = item?.expires != nil
            id = item?.id
        }
    }
    @ObservedObject var model: Model
    @ObservedObject var book = ResponsePreferences.shared
    @StateObject private var draft = Draft()
    var body: some View {
        Section(Language.pick("Response preferences", "Побажання до відповідей")) {
            Text("Your request comes first. Project preferences apply when all attached files belong to that folder. Choosing a project grants no file access.")
            ForEach(book.entries) { item in
                VStack(alignment: .leading) {
                    Text(verbatim: item.text)
                    Text("Saved by you · \(item.folder?.path ?? "General") · \(item.expires.map { "until " + $0.formatted() + " or quit" } ?? "until forgotten")").font(.caption)
                    HStack {
                        Button("Edit") { draft.load(item) }
                        Button("Forget") { book.save(nil, replacing: item.id); draft.load(); model.newChat() }
                    }
                }
            }
            TextField("For diagnostics, give the conclusion first", text: $draft.text)
            Toggle("Only for the next hour", isOn: $draft.temporary)
            HStack {
                Button(draft.folder?.path ?? "Choose project…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let path = panel.url?.path,
                       let folder = ArchiveGrant(folder: path, content: false, session: false) { draft.folder = folder }
                }
                if draft.folder != nil { Button("General") { draft.folder = nil } }
                Button("Save") {
                    let item = ResponsePreference(id: draft.id ?? UUID(), text: draft.text.trimmingCharacters(in: .whitespacesAndNewlines),
                        folder: draft.folder, expires: draft.temporary ? Date().addingTimeInterval(3600) : nil)
                    book.save(item, replacing: draft.id)
                    if draft.id != nil { model.newChat() }
                    draft.load()
                }.disabled(draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.text.count > 160 || (draft.id == nil && book.entries.count >= 8))
                Button("Cancel") { draft.load() }
            }
            Text("Up to 8 preferences, 160 characters each. Editing or forgetting starts a fresh chat. Reactions fade after six hours and never become saved preferences.")
            ForEach([false, true], id: \.self) { sound in
                if let evidence = model.attention.summary(sound: sound, now: Date()) { Text(verbatim: evidence).font(.caption) }
            }
            if !model.attention.isEmpty { Button("Clear recent reactions") { model.attention = AttentionHistory() } }
        }.disabled(model.busy)
    }
}
