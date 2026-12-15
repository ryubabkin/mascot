// The Memory tab: what it has learned about the user.
import SwiftUI

extension SettingsView {
    // What it has learned, where the user can read and forget every bit of it.
    var knowsTab: some View {
        SwiftUI.Form {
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
                    LabeledContent { Button(Language.pick("Delete", "Видалити")) { Notes.delete(line); model.objectWillChange.send() } }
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
        .formStyle(.grouped)
        .modifier(Fitted())
    }
}
