// The Memory page: how you like its answers, and what it has learned about you.
import SwiftUI

extension SettingsView {
    // What it has learned, where the user can read and forget every bit of it.
    var memoryPage: some View {
        Group {
            if model.presenting {
                Text(Language.pick("Memory is hidden while sharing.", "Пам’ять приховано під час показу екрана."))
            } else { memoryDetails }
        }
        .onChange(of: model.presenting) { _, on in if on { memoryForm.preview = nil } }
    }

    @ViewBuilder private var memoryDetails: some View {
        Group {
            ResponseEditor(model: model)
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
                    Text(Language.pick("Notes from the local model stay on this Mac unless you choose them for a question.",
                                       "Нотатки локальної моделі лишаються на цьому Mac, доки ви не виберете їх для запитання."))
                }
            }
            Section {
                // Its own notes on drawing scenes, rewritten by itself after each stroke or shake.
                let drawn = model.book.lessons.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                ForEach(drawn, id: \.self) { line in
                    LabeledContent { Button(Language.pick("Delete", "Видалити")) { model.book.setLessons(drawn.filter { $0 != line }.joined(separator: "\n")); model.objectWillChange.send() } }
                        label: { Text(verbatim: line); Text(Language.pick("about its scenes", "про його сцени")) }
                }
                // Its notes about you, written when a conversation goes quiet; nothing is taken from one in which something private was read.
                let notes = Notes.all
                let legacy = Notes.legacyLines(notes)
                if !legacy.isEmpty {
                    Text(Language.pick("Old notes don't say which folder they came from. Look through them after removing a folder.",
                                       "У старих нотатках не вказано, з якої вони папки. Перегляньте їх, коли прибираєте папку."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !notes.isEmpty {
                    Text(Language.pick("Deleting a note starts a new conversation.", "Після видалення нотатки почнеться нова розмова."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(notes, id: \.self) { line in
                    LabeledContent { Button(Language.pick("Delete", "Видалити")) { model.deleteMemory(line) }.disabled(model.busy) }
                        label: { Text(verbatim: line); Text(legacy.contains(line) ? Language.pick("old note", "стара нотатка") : Language.pick("its notes about you", "його нотатки про вас")) }
                }
                // What its looks learned about how you take it: its own sentences, given back to it after a restart.
                let taken = Notes.lines(in: Notes.looks)
                ForEach(taken, id: \.self) { line in
                    LabeledContent { Button(Language.pick("Delete", "Видалити")) { Notes.delete(line, in: Notes.looks); model.objectWillChange.send() } }
                        label: { Text(verbatim: line); Text(Language.pick("your reactions", "ваші реакції")) }
                }
                // Your usual pace: counts only, learned from the past weeks; told with each request beside the numbers now.
                if !model.rhythm.empty {
                    LabeledContent { Button(Language.pick("Delete", "Видалити")) { model.rhythm = Rhythm(); model.rhythmChanged(); model.objectWillChange.send() } }
                        label: { Text(verbatim: model.rhythm.summary(uk: Language.isUkrainian)); Text(Language.pick("your usual pace", "ваш звичний темп")) }
                }
                if drawn.isEmpty && notes.isEmpty && taken.isEmpty && model.rhythm.empty { status(Language.pick("Nothing yet.", "Поки що нічого.")) }
            } header: { Text(Language.pick("What it has learned", "Чого він навчився")) }
        }
        .sheet(item: $memoryForm.preview) { preview in
            if !model.presenting { MemoryQuestion(model: model, openedAt: preview.turn, notes: preview.lines) }
        }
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
            Text(Language.pick("Only your question and checked notes go to Claude for this answer. They are not added to the conversation.",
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
                    Button(Language.pick("Switch to local and ask", "Перейти на Mac і запитати")) {      // the engine stays local afterwards, as Settings → Claude sets it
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
        @Published var temporary = false
        @Published var id: UUID?
        func load(_ item: ResponsePreference? = nil) {
            text = item?.text ?? ""
            temporary = item?.expires != nil
            id = item?.id
        }
    }
    @ObservedObject var model: Model
    @ObservedObject var book = ResponsePreferences.shared
    @StateObject private var draft = Draft()
    private func clock(_ at: Date) -> String { at.formatted(date: .omitted, time: .shortened) }
    var body: some View {
        Section(Language.pick("Response preferences", "Побажання до відповідей")) {
            ForEach(book.entries.filter { ($0.expires ?? .distantFuture) > Date() }) { item in
                VStack(alignment: .leading) {
                    Text(verbatim: item.text)
                    if let until = item.expires { Text(Language.pick("Until \(clock(until))", "До \(clock(until))")).font(.caption) }
                    HStack {
                        Button(Language.pick("Edit", "Редагувати")) { draft.load(item) }
                        Button(Language.pick("Delete", "Видалити")) { book.save(nil, replacing: item.id); draft.load(); model.newChat() }
                    }
                }
            }
            if let suggestion = model.attention.draft(now: Date()), draft.text.isEmpty, draft.id == nil {
                Button(Language.pick("See a suggestion from your reactions", "Пропозиція за вашими реакціями")) {
                    draft.text = suggestion == .less
                        ? Language.pick("I prefer fewer interruptions.", "Волію, щоб мене рідше відволікали.")
                        : Language.pick("I welcome more frequent updates.", "Хочу отримувати оновлення частіше.")
                }
            }
            TextField(Language.pick("For example: give the conclusion first", "Наприклад: спершу висновок"), text: $draft.text)
            Toggle(Language.pick("Only for the next hour", "Лише на годину"), isOn: $draft.temporary)
            HStack {
                Button(Language.pick("Save", "Зберегти")) {
                    let item = ResponsePreference(id: draft.id ?? UUID(), text: draft.text.trimmingCharacters(in: .whitespacesAndNewlines),
                        expires: draft.temporary ? Date().addingTimeInterval(3600) : nil)
                    book.save(item, replacing: draft.id)
                    if draft.id != nil { model.newChat() }
                    draft.load()
                }.disabled(draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.text.count > 160 || (draft.id == nil && book.context(now: Date()).count >= 8))
                Button(Language.pick("Cancel", "Скасувати")) { draft.load() }.disabled(draft.text.isEmpty && draft.id == nil)
            }
            Text(Language.pick("Up to 8, 160 characters each. Changing one starts a new conversation.", "До 8, по 160 символів. Після зміни почнеться нова розмова.")).font(.caption).foregroundStyle(.secondary)
            ForEach([false, true], id: \.self) { sound in
                if let evidence = model.attention.summary(sound: sound, now: Date()) { Text(verbatim: evidence).font(.caption) }
            }
            if !(model.attention.isEmpty && model.sceneLearning.isEmpty) {
                Button(Language.pick("Clear recent reactions", "Очистити недавні реакції")) { model.attention = AttentionHistory(); model.sceneLearning = SceneLearning() }
            }
        }.disabled(model.busy)
    }
}
