// The Privacy page: what holds for everything it does: the folders it may read, the apps it never sees, a shared screen,
// what it does without asking. A choice of one feature is in its block (Settings+Features.swift).
import SwiftUI

extension SettingsView {
    @ViewBuilder var privacyPage: some View {
        Section {
            LabeledContent {
                Button(Language.pick("Add a folder…", "Додати папку…")) {
                    if let chosen = pickFolder(), chosen != Setup.home, !Setup.strings("readable").contains(Setup.shorten(chosen)) { change("readable", Setup.strings("readable") + [Setup.shorten(chosen)]) }
                }
            } label: {
                label(Language.pick("Folders Claude can read", "Папки, які Claude може читати"), Language.pick("Files anywhere else need your click.", "Для інших файлів потрібен ваш дозвіл."))
            }
            ForEach(Setup.strings("readable"), id: \.self) { folder in
                LabeledContent(folder) { Button(Language.pick("Remove", "Прибрати")) { change("readable", Setup.strings("readable").filter { $0 != folder }) } }
            }
            setupProblem
        }
        ArchiveSettings(model: model)
        Section {
            Toggle(isOn: $model.hideBuddyWhileSharing) {
                label(Language.pick("Hide while sharing the screen", "Ховатися під час показу екрана"),
                      !ScreenWatch.available ? Language.pick("This Mac can't tell when the screen is shared.", "Цей Mac не може визначити, коли екран показують.")
                      : model.hideBuddyWhileSharing ? Language.pick("On all displays, also while the screen is recorded.", "На всіх екранах, також під час запису екрана.")
                      : Language.pick("Viewers can see new replies, cards and drawings.", "Глядачі бачитимуть нові відповіді, картки й малюнки."))
            }
            .disabled(!ScreenWatch.available)
            // Apps never pictured: left out of every look, their controls never read, their sound never kept.
            fold("Apps it never sees or hears · \(privateApps.list.count)", "Програми, яких він не бачить і не чує · \(privateApps.list.count)", key: "privateApps") {
                ForEach(privateApps.list, id: \.self) { id in
                    LabeledContent { Button(Language.pick("Remove", "Прибрати")) { privateApps.save(privateApps.list.filter { $0 != id }) } } label: { Text(verbatim: PrivateApps.name(id)) }
                }
                Menu(Language.pick("Add an open app", "Додати відкриту програму")) {
                    ForEach(PrivateApps.running(except: privateApps.list), id: \.id) { app in
                        Button { privateApps.save(privateApps.list + [app.id]) } label: { Text(verbatim: app.name) }
                    }
                }
            }
        } header: { Text(Language.pick("Screen and sound", "Екран і звук")) }
        Section {
            ownActionSwitches
            ForEach(picks.freed.filter(Connectors.isConnectorTool), id: \.self) { tool in
                LabeledContent(Connectors.label(tool)) { Button(Language.pick("Ask again", "Знову питати")) { picks.askAgain(tool) } }
            }
            status(ownActionsNote)
        } header: { Text(Language.pick("Allowed without asking", "Дозволено без запиту")) }
        footer: { privacyLink }
        .onAppear { picks.refresh() }
    }
    // Its own actions, each with a switch: here, and on General until the user has seen them once.
    var ownActionSwitches: some View {
        ForEach(Connectors.ownActions, id: \.self) { tool in
            Toggle(Connectors.ownActionName(tool), isOn: Binding(get: { picks.freed.contains(tool) }, set: { $0 ? picks.free(tool) : picks.askAgain(tool) }))
        }
    }
    var ownActionsNote: String {
        Language.pick("It still asks after reading a web page, when it only overheard you, or when you had not asked for anything.", "Після читання вебсторінки, для випадково почутих слів або якщо ви нічого не просили, усе одно буде запит.")
    }
}
