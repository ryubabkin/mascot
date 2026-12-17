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
            if model.memoryDeleteFailed {
                Text(Language.pick("Could not delete the note. Please try again.", "Не вдалося видалити нотатку. Спробуйте ще раз."))
            }
            if model.engine == "cloud" && !Notes.all.isEmpty {
                Section {
                    Button(Language.pick("Ask with saved notes…", "Запитати з нотатками…")) {
                        memoryForm.preview = MemoryPreview(turn: model.turn, lines: Notes.all)
                    }.disabled(model.busy || model.presenting)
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
                ForEach(notes, id: \.self) { line in
                    LabeledContent { Button(Language.pick("Delete", "Видалити")) { model.deleteMemory(line) } }
                        label: { Text(verbatim: line); Text(Language.pick("its notes about you", "його нотатки про вас")) }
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
