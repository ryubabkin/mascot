import SwiftUI

@MainActor private final class WordForm: ObservableObject {
    @Published var query = ""
    @Published var word = ""
    @Published var pronunciation = ""
    @Published var uk = Language.isUkrainian
    @Published var reset = false
}

struct VocabularyEditor: View {
    @ObservedObject var book: WordBook
    let model: Model
    @StateObject private var form = WordForm()
    var body: some View {
        Section(Language.pick("Personal vocabulary", "Власний словник")) {
            TextField(Language.pick("Active project (empty for general)", "Активний проєкт (порожнє для загального)"), text:$book.scope)
            Toggle(Language.pick("Learn mixed-case terms from typed project requests", "Вчити назви з різним регістром у введених запитах проєкту"), isOn:Binding(get:{ book.data.learn }, set:{ on in book.edit { $0.learn = on } }))
            Text(Language.pick("Project scope lasts until quit. Blank selects general terms. Only local speech uses this dictionary.", "Проєкт діє до виходу. Залиште порожнім для загальних слів. Словник використовується локально.")).font(.caption)
            TextField(Language.pick("Spelling", "Написання"), text:$form.word)
            TextField(Language.pick("Pronunciation (optional)", "Вимова (необов’язково)"), text:$form.pronunciation)
            HStack {
                Picker("",selection:$form.uk) { Text("English").tag(false); Text("Українська").tag(true) }.labelsHidden()
                Button(Language.pick("Test", "Прослухати")) {
                    model.speaker.say(form.pronunciation.isEmpty ? form.word : form.pronunciation, always:true, ukrainian:form.uk)
                }.disabled(form.word.isEmpty || model.busy || model.speaking || model.inCallNow || model.sharedHolds)
                Button(Language.pick("Save", "Зберегти")) {
                    let term = Vocabulary.Term(word:form.word, language:form.uk ? "uk":"en", scope:book.scope, spoken:form.pronunciation)
                    book.edit { $0.save(term, now:Date()) }
                    form.word = ""; form.pronunciation = ""
                }.disabled(Vocabulary.key(form.word).isEmpty || form.word.count > 64 || form.pronunciation.count > 100)
            }
            TextField(Language.pick("Search vocabulary", "Пошук у словнику"), text:$form.query)
            ForEach(book.data.terms.filter { $0.scope == book.scope && (form.query.isEmpty || $0.word.localizedCaseInsensitiveContains(form.query)) }) { t in
                VStack(alignment:.leading) {
                    Button(t.word + (t.spoken.isEmpty ? "" : " → " + t.spoken)) {
                        form.word = t.word; form.pronunciation = t.spoken; form.uk = t.language == "uk"
                    }
                    Text(t.language + " · " + (t.confirmed ? Language.pick("confirmed","підтверджено") : Language.pick("typed","введено")) + " · " + t.lastUse.formatted() + " · Δ\(t.corrections.count)").font(.caption)
                    HStack {
                        Button(t.pinned ? Language.pick("Unpin","Відкріпити") : Language.pick("Pin","Закріпити")) { update(t) { $0.pinned.toggle() } }
                        Button(t.enabled ? Language.pick("Disable","Вимкнути") : Language.pick("Enable","Увімкнути")) { if t.enabled { book.edit { $0.demote(t.id, now:Date()) } } else { update(t) { $0.enabled = true } } }
                        Button(Language.pick("Forget","Забути")) { book.edit { $0.terms.removeAll { $0.id == t.id } } }
                    }
                }
            }
            Button(Language.pick("Reset vocabulary…","Скинути словник…")) { form.reset = true }
                .confirmationDialog(Language.pick("Forget all vocabulary in every project?", "Забути словник усіх проєктів?"),isPresented:$form.reset) {
                    Button(Language.pick("Reset","Скинути"),role:.destructive) { book.edit { $0 = Vocabulary() }; book.scope = ""; form.word = ""; form.pronunciation = "" }
                }
        }
    }
    private func update(_ t: Vocabulary.Term, _ action: (inout Vocabulary.Term) -> Void) {
        book.edit { data in
            if let i = data.terms.firstIndex(where: { $0.id == t.id }) { action(&data.terms[i]) }
        }
    }
}
