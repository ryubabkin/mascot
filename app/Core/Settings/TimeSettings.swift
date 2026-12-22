import SwiftUI

struct TimeSettings: View {
    @ObservedObject var model: Model
    @ObservedObject var book = TimeBook.shared
    var body: some View {
        if !model.presenting && !model.sharedHolds {
            Toggle(isOn: $book.enabled) {
                Text(Language.pick("Count time in apps", "Рахувати час у програмах"))
                Text(Language.pick("Stays on this Mac. No window titles or screenshots.", "Дані лишаються на цьому Mac. Без назв вікон і знімків."))
            }
            if book.enabled {
                Toggle(Language.pick("Pause until I quit", "Пауза, доки не закрию"), isOn: $book.paused)
                Toggle(Language.pick("Leave out meetings", "Не враховувати зустрічі"), isOn: $book.calendar)
                    .disabled(!MacTools.hasAccess(.event))
            }
            Picker(Language.pick("Counts as", "Зараховувати як"), selection: $book.workspace) {
                Text(Language.pick("Personal", "Особисте")).tag(0); Text(Language.pick("Work", "Робота")).tag(1)
            }
            Stepper(Language.pick("Keep for \(book.retention) days", "Зберігати днів: \(book.retention)"), value: $book.retention, in: 1...14)
            let lines = book.ledger.report(book.workspace)
            ForEach(lines, id: \.self) { Text(verbatim: $0).font(.caption) }
            ForEach(book.ledger.days.filter { $0.workspace == book.workspace }, id: \.date) { day in
                DisclosureGroup(day.date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: Locale(identifier: Language.isUkrainian ? "uk_UA" : "en_US")))) {
                    ForEach((day.applications ?? [:]).keys.sorted(), id: \.self) { bundle in
                        if !PrivateApps.covers(bundle) {
                            let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)?.deletingPathExtension().lastPathComponent ?? bundle
                            Text(verbatim: name + " · " + String(Int((day.applications?[bundle] ?? 0)/60)) + Language.pick(" min", " хв"))
                        }
                    }
                }
            }
            if !lines.isEmpty {
                Button(Language.pick("Ask Claude about my time (without app names)", "Запитати Claude про мій час (без назв програм)")) {
                    model.askOnce("Describe my longest observed intervals. Gaps are unmeasured, single-app time is not proof of productivity. Minutes are subsets of active time.\n" + lines.joined(separator:"\n"), notes: [], openedAt: model.turn)
                }.disabled(model.busy || !model.online || model.engine != "cloud")
            }
            Button(Language.pick("Delete all", "Видалити все")) { book.clear() }.disabled(book.ledger.days.isEmpty)
        }
    }
}
