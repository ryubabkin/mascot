import SwiftUI

struct TimeSettings: View {
    @ObservedObject var model: Model
    @ObservedObject var book = TimeBook.shared
    var body: some View {
        if !model.presenting && !model.sharedHolds {
            Toggle("Keep local daily activity totals", isOn: $book.enabled)
            Text("Daily totals per non-private app stay on this Mac. No window titles, keystrokes or screenshots. Estimates exclude private apps, gaps and idle time. Single-app activity cannot establish concentration. Focus and calendar minutes are subsets of active time.")
            if book.enabled {
                Toggle("Pause tracking until resumed or quit", isOn: $book.paused)
                Toggle("Exclude calendar busy time from uninterrupted intervals", isOn: $book.calendar)
                    .disabled(!MacTools.hasAccess(.event))
            }
            Picker("Workspace", selection: $book.workspace) {
                Text("Personal").tag(0); Text("Work").tag(1)
            }
            Stepper("Keep \(book.retention) days", value: $book.retention, in: 1...14)
            let lines = book.ledger.report(book.workspace)
            ForEach(lines, id: \.self) { Text(verbatim: $0).font(.caption) }
            ForEach(book.ledger.days.filter { $0.workspace == book.workspace }, id: \.date) { day in
                DisclosureGroup("Apps · " + day.date.formatted(date: .abbreviated, time: .omitted)) {
                    ForEach((day.applications ?? [:]).keys.sorted(), id: \.self) { bundle in
                        if !PrivateApps.covers(bundle) {
                            let name = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)?.deletingPathExtension().lastPathComponent ?? bundle
                            Text(verbatim: name + " · " + String(Int((day.applications?[bundle] ?? 0)/60)) + " min")
                        }
                    }
                }
            }
            if !lines.isEmpty {
                Button("Ask Claude about totals once, without app names") {
                    model.askOnce("Describe my longest observed intervals. Gaps are unmeasured, single-app time is not proof of productivity. Minutes are subsets of active time.\n" + lines.joined(separator:"\n"), notes: [], openedAt: model.turn)
                }.disabled(model.busy || !model.online || model.engine != "cloud")
            }
            Button("Delete all activity totals") { book.clear() }.disabled(book.ledger.days.isEmpty)
        }
    }
}
