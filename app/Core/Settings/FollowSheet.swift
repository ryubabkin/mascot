// "Add…" under Following (Settings+Notifications.swift): a channel or site, the YouTube subscriptions, a topic,
// something in a connector, or a folder. The click on Add is the user's own yes, so no card asks again. The limits are Model+Follows.swift's.
import SwiftUI

@MainActor final class FollowForm: ObservableObject {
    enum Kind: String, CaseIterable, Identifiable {
        case site, youtube, topic, connector, folder
        var id: String { rawValue }
        var title: String {
            switch self {
            case .site: Language.pick("Channel or site", "Канал або сайт")
            case .youtube: "YouTube"
            case .topic: Language.pick("Topic", "Тема")
            case .connector: Language.pick("Connector", "Конектор")
            case .folder: Language.pick("Folder", "Папка")
            }
        }
        // How often it may look, in hours; the first is the usual.
        var every: [Int] { self == .site ? [1, 6, 24] : [24, 72, 168] }
    }
    @Published var open = false
    @Published var working = false
    @Published var noFeed = false
    @Published var problem = ""
    @Published var kind = Kind.site { didSet { if kind != oldValue { hours = kind.every[0]; problem = ""; noFeed = false } } }
    @Published var name = ""
    @Published var address = ""
    @Published var topic = ""
    @Published var connector = ""
    @Published var folder = ""
    @Published var words = ""
    @Published var hours = 1
    @Published var days = 1
    let youtube = YouTubeForm()
    private var round = 0      // a sheet closed while a site is fetched: what comes back adds nothing

    func start(_ model: Model, _ first: Kind = .site) {
        youtube.clear()
        round += 1; working = false; problem = ""; noFeed = false; kind = first; hours = first.every[0]; days = 1
        name = ""; address = ""; topic = ""; words = ""
        connector = Self.connectors(model).first?.name ?? ""; folder = model.downloadsFolder; open = true
    }
    func close() { youtube.clear(); round += 1; working = false; open = false }
    static func connectors(_ model: Model) -> [Connector] { model.connectors.filter { Connectors.named($0.name, in: model.connectors) != nil } }

    var full: Bool {
        switch kind {
        case .site: !address.trimmed.isEmpty && refusal == nil
        case .youtube: youtube.found != nil
        case .topic: !topic.trimmed.isEmpty
        case .connector: !topic.trimmed.isEmpty && !connector.isEmpty
        case .folder: !folder.isEmpty
        }
    }
    // An address as people type it: without its scheme it is https.
    private var url: String { let a = address.trimmed; return a.contains("://") ? a : "https://" + a }

    var source: FollowSource? { address.trimmed.isEmpty ? nil : Watch.allowedPage(url).flatMap(FollowSource.of) }
    // What the address is, said while it is typed; and why not, for the ones that can't be followed.
    var recognised: String? {
        switch source {
        case .youtube?: Language.pick("YouTube: tells you about new videos.", "YouTube: розповість про нові відео.")
        case .telegram?: Language.pick("Telegram channel: tells you about new posts.", "Канал у Telegram: розповість про нові дописи.")
        default: nil
        }
    }
    var refusal: String? {
        switch source {
        case .reddit?: Language.pick("Reddit no longer lets apps read its feeds. Try Topic instead.", "Reddit більше не дає застосункам читати свої стрічки. Спробуйте вкладку «Тема».")
        case .x?: Language.pick("X has no free feed. If you have a connector for X, choose Connector.", "X не має безкоштовної стрічки. Якщо у вас є конектор для X, виберіть вкладку «Конектор».")
        case .telegramPrivate?: Language.pick("Only public Telegram channels work: t.me/name.", "Підходять лише публічні канали Telegram: t.me/name.")
        default: nil
        }
    }

    // changes: the site itself, for changes, when it has no feed.
    func add(_ model: Model, changes: Bool = false) async {
        guard full, !working, kind != .youtube else { return }
        problem = ""; noFeed = false
        if kind == .folder {
            let now = Date()
            var watch = Watch(kind: .file, target: folder, since: now, ends: now.addingTimeInterval(Double(days) * 86_400))
            watch.words = String(words.trimmed.prefix(100))
            let done = model.startWatch(watch, now: now, typed: true)
            if done.ok { close() } else { problem = done.line }
            return
        }
        let given = name.trimmed, host = URL(string: url)?.host ?? ""
        let called = Follow.cleanName(!given.isEmpty ? given : kind == .site ? host : topic.trimmed)
        if kind == .site, Watch.allowedPage(url) == nil { problem = Language.pick("Only a public https address works.", "Підходить лише публічна адреса https."); return }
        let nameless = kind == .site && given.isEmpty && !changes
        if !nameless, model.follows.contains(where: { $0.name.lowercased() == called.lowercased() }) {
            problem = Language.pick("“\(called)” is on the list already. Choose another name.", "«\(called)» уже є у списку. Виберіть іншу назву."); return
        }
        if kind == .topic, model.follows.filter({ $0.kind == .search }).count >= Follow.searchTopics {
            problem = Language.pick("\(Follow.searchTopics) topics is the most. Remove one first.", "Найбільше \(Follow.searchTopics) тем. Спершу приберіть одну."); return
        }
        if kind == .connector, model.follows.filter({ $0.kind == .connector && $0.connector == connector }).count >= Follow.searchBatch {
            problem = Language.pick("\(Follow.searchBatch) for one connector is the most. Remove one first.", "Найбільше \(Follow.searchBatch) для одного конектора. Спершу приберіть одне."); return
        }
        var args: [String: Any] = ["name": called, "hours": hours]
        switch kind {
        case .site: args["url"] = url; args["nameless"] = nameless; if changes { args["page"] = "changes"; args["minutes"] = hours * 60; args["days"] = Follow.longestPageDays }
        case .topic: args["search"] = topic.trimmed
        default: args["search"] = topic.trimmed; args["connector"] = connector
        }
        round += 1; let mine = round
        working = true
        let done = await model.addFollow(args, typed: true, still: { [weak self] in self?.round == mine })
        guard round == mine else { return }
        working = false
        if done.0 { close(); return }
        // Also a channel followed through the feed its page names, such as one of the YouTube subscriptions.
        let known = done.1.hasSuffix("followed already.") || model.follows.contains { $0.source == url || $0.page == url }
        if case .telegram(let posts)? = source {
            problem = model.follows.contains { $0.source == posts.absoluteString } ? Language.pick("That is on the list already.", "Це вже є у списку.")
                : done.1 == Follow.unreachable ? Language.pick("Telegram couldn't be reached. Try again later.", "Немає зв’язку з Telegram. Спробуйте пізніше.")
                : Language.pick("This channel shows no public posts. Check its name.", "Цей канал не має публічних дописів. Перевірте його назву.")
            return
        }
        let away = done.1 == Follow.unreachable
        noFeed = kind == .site && !changes && !known && !away
        problem = known ? Language.pick("That is on the list already.", "Це вже є у списку.")
            : away ? Language.pick("That site couldn't be reached. Check the address and the connection.", "Не вдалося відкрити цей сайт. Перевірте адресу й з’єднання.")
            : noFeed ? Language.pick("No news feed was found there. The page itself can be checked for changes for \(Follow.longestPageDays) days.", "Стрічки новин там не знайдено. Можна \(Follow.longestPageDays) днів стежити за змінами на самій сторінці.")
            : Language.pick("That couldn't be added.", "Це не вдалося додати.")
    }
}

private extension String { var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) } }

struct FollowSheet: View {
    @ObservedObject var form: FollowForm
    @ObservedObject var model: Model
    @ObservedObject private var youtube: YouTubeForm
    init(form: FollowForm, model: Model) { self.form = form; self.model = model; youtube = form.youtube }

    var body: some View {
        VStack(spacing: 0) {
            SwiftUI.Form {
                Picker("", selection: $form.kind) { ForEach(FollowForm.Kind.allCases) { Text(verbatim: $0.title).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden()
                switch form.kind {
                case .site:
                    TextField(Language.pick("Address", "Адреса"), text: $form.address, prompt: Text(verbatim: "youtube.com/@name, t.me/name, example.com"))
                    if let r = form.recognised { note(r) }
                    if let r = form.refusal { Text(verbatim: r).font(.caption).foregroundStyle(.red) }
                    naming
                    often
                case .youtube:
                    YouTubeSetup(form: youtube, model: model) { form.kind = .site }
                case .topic:
                    TextField(Language.pick("Topic", "Тема"), text: $form.topic, prompt: Text(Language.pick("new space missions", "нові космічні місії")))
                    often
                case .connector:
                    let all = FollowForm.connectors(model)
                    if all.isEmpty { note(Language.pick("No connectors yet. Add one on claude.ai, then use Check now in Connections.", "Конекторів ще немає. Додайте на claude.ai, а потім натисніть «Перевірити» в Підключеннях.")) }
                    else {
                        Picker(Language.pick("Connector", "Конектор"), selection: $form.connector) { ForEach(all) { Text(verbatim: $0.name).tag($0.name) } }
                        TextField(Language.pick("What to look for", "Що шукати"), text: $form.topic, prompt: Text(Language.pick("mail from my bank", "листи від банку")))
                        often
                    }
                case .folder:
                    LabeledContent(Language.pick("Folder", "Папка")) {
                        HStack {
                            Text(verbatim: Setup.shorten(form.folder)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                            Button(Language.pick("Choose…", "Вибрати…")) { if let chosen = NSOpenPanel.folder()?.path { form.folder = chosen } }
                        }
                    }
                    TextField(Language.pick("File name contains", "Назва файлу містить"), text: $form.words, prompt: Text(Language.pick("any file", "будь-який файл")))
                    Picker(Language.pick("Stop after", "Припинити через"), selection: $form.days) {
                        Text(Language.pick("A day", "День")).tag(1); Text(Language.pick("A week", "Тиждень")).tag(7)
                    }
                }
                if form.kind != .youtube { note(cost) }
                if !form.problem.isEmpty { Text(verbatim: form.problem).font(.caption).foregroundStyle(.red) }
            }
            .formStyle(.grouped)
            HStack {
                if form.working || youtube.working { ProgressView().controlSize(.small) }
                Spacer()
                Button(Language.pick("Cancel", "Скасувати"), role: .cancel) { form.close() }.keyboardShortcut(.cancelAction)
                if form.noFeed { Button(Language.pick("Watch for changes", "Стежити за змінами")) { Task { await form.add(model, changes: true) } } }
                if form.kind == .youtube {
                    if model.youtube == nil {
                        if youtube.found != nil {
                            Button(Language.pick("Follow them", "Стежити за ними")) { if youtube.take(model) { form.close() } }.keyboardShortcut(.defaultAction)
                        } else {
                            Button(Language.pick("Read my subscriptions", "Прочитати підписки")) { Task { await youtube.find(model) } }
                                .keyboardShortcut(.defaultAction).disabled(youtube.working || youtube.handle.isEmpty || youtube.key.isEmpty)
                        }
                    }
                } else { Button(Language.pick("Add", "Додати")) { Task { await form.add(model) } }
                    .keyboardShortcut(.defaultAction).disabled(!form.full || form.working) }
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 500).fixedSize(horizontal: false, vertical: true)
    }
    private var naming: some View {
        TextField(Language.pick("Name", "Назва"), text: $form.name, prompt: Text(Language.pick("optional", "необов’язково")))
    }
    private var often: some View {
        Picker(Language.pick("Check", "Перевіряти"), selection: $form.hours) { ForEach(form.kind.every, id: \.self) { Text(verbatim: Self.every($0)).tag($0) } }
    }
    static func every(_ hours: Int) -> String {
        switch hours {
        case 1: Language.pick("Every hour", "Щогодини")
        case 24: Language.pick("Daily", "Щодня")
        case 168: Language.pick("Weekly", "Щотижня")
        case let h where h % 24 == 0: Language.pick("Every \(h / 24) days", "Раз на \(h / 24) дні")
        default: Language.pick("Every \(hours) hours", "Раз на \(hours) годин")
        }
    }
    private var cost: String {
        switch form.kind {
        case .site: Language.pick("Uses no tokens. The site sees an ordinary visit.", "Не витрачає токенів. Сайт бачить звичайне відвідування.")
        case .youtube: ""
        case .topic: Language.pick("Claude searches the web. Uses tokens each time.", "Claude шукає в інтернеті. Щоразу витрачає токени.")
        case .connector: Language.pick("Claude reads through the connector and changes nothing. Uses tokens each time.", "Claude лише читає через конектор і нічого не змінює. Щоразу витрачає токени.")
        case .folder: Language.pick("Uses no tokens. Tells you about the first new file, then stops.", "Не витрачає токенів. Повідомить про перший новий файл і припинить.")
        }
    }
    private func note(_ text: String) -> some View { Text(verbatim: text).font(.caption).foregroundStyle(.secondary) }
}
