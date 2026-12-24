// The speech cloud. It shows an answer, and only what can't be done any other way:
// an approval, a question, or the speech model download.
import SwiftUI
import AppKit
import Charts

struct CloudShape: Shape {
    var tailX: Double     // where the tail points, from the left edge
    var below = false
    func path(in r: CGRect) -> Path {
        let body = CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height - 12)
        var p = Path(roundedRect: body, cornerRadius: 22)
        var tail = Path()
        tail.move(to: CGPoint(x: r.minX + tailX - 12, y: body.maxY - 1))
        tail.addQuadCurve(to: CGPoint(x: r.minX + tailX + 2, y: r.maxY), control: CGPoint(x: r.minX + tailX - 2, y: body.maxY + 3))
        tail.addQuadCurve(to: CGPoint(x: r.minX + tailX + 12, y: body.maxY - 1), control: CGPoint(x: r.minX + tailX + 4, y: body.maxY + 4))
        p = p.union(tail)
        return below ? p.applying(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: r.minY + r.maxY)) : p
    }
}

// An observable object, not @State: the Command Line Tools lack the SwiftUI macro plugin.
@MainActor final class Measured: ObservableObject { @Published var height: Double = 20 }

// Text that takes only the height it needs, and scrolls beyond a limit.
struct Fitting<Content: View>: View {
    var limit: Double = 300
    var follow: Bool                 // keep the end in view while the answer is streaming
    @ViewBuilder var content: Content
    @StateObject private var size = Measured()

    var body: some View {
        ScrollView {
            content.frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: Double.self) { $0.size.height } action: { size.height = $0 }
        }
        .defaultScrollAnchor(follow ? .bottom : .top)
        .frame(height: min(size.height, limit))
    }
}

struct Cloud: View {
    @ObservedObject var model: Model
    var tailX: Double
    var below = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.urgent && model.approvals.isEmpty && model.questions.isEmpty && model.notices.isEmpty { UrgentBanner() }
            if let a = model.approvals.first {
                ApprovalCard(model: model, approval: a, waiting: model.approvals.count - 1).id(a.id)
            } else if let q = model.questions.first {
                QuestionCard(model: model, questions: q).id(q.id)
            } else if !model.researchLanes.isEmpty && !model.presenting && !model.sharedHolds {
                HStack {
                    ForEach(model.researchLanes, id: \.self) { i in
                        Button("Stop research \(i + 1)") { model.send(["type":"cancel_research", "id":model.researchID, "index":i]) }
                    }
                }
            } else if model.needsSpeechModel {
                speechModelCard
            } else if let notice = model.notices.first {
                noticeCard(notice)
            } else if let offer = model.characterOffer {
                characterOfferCard(offer)
            } else if let report = model.report, model.reportOpen, !model.busy {
                reportCard(report)
            } else if let found = model.clip {
                clipCard(found)
            } else if let shot = model.screenshot {
                screenshotCard(shot)
            } else {
                if model.showsCompaction {
                    Text(Language.pick("Summarizing earlier messages…", "Підсумовую попередні повідомлення…"))
                        .font(.callout).foregroundStyle(.secondary)
                } else { answer }
                if let new = model.offeredReplacement, !model.busy {
                    HStack { Spacer(); Button(Language.pick("Replace", "Замінити")) { model.replaceSelection(with: new) }.controlSize(.small) }
                }
                if let note = model.replaceNote, !model.busy {
                    Text(note).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                if model.copied && !model.busy {
                    Label(Language.pick("Copied to the clipboard", "У буфері"), systemImage: "checkmark").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                if model.unread {
                    HStack { Spacer(); Button(Language.pick("Got it", "Зрозуміло")) { model.clicked() }.controlSize(.small) }
                }
            }
            if !model.attachments.isEmpty && model.approvals.isEmpty && model.questions.isEmpty { files }
            if model.typing && model.clip == nil && model.attachments.isEmpty { typingLine }
        }
        .padding(14)
        .padding(below ? .top : .bottom, 12)       // room for the tail
        .frame(width: 340)
        .glassEffect(.regular, in: CloudShape(tailX: tailX, below: below))
    }

    private var typingLine: some View {
        KeyField(model: model, placeholder: Language.pick("Type to me", "Напишіть мені")) { model.sendTyped() }
    }

    private var answer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !model.text.isEmpty || model.card != nil {
                // One scrolling area, so a long card and its sentence never outgrow the screen.
                Fitting(limit: 340, follow: model.busy && model.card == nil) {
                    VStack(alignment: .leading, spacing: 10) {
                        if let used = model.usedSource { Label(used, systemImage: "paperclip").font(.system(size: 10, design: .rounded)).foregroundStyle(.secondary).lineLimit(2) }
                        if let card = model.card { CardView(card: card) }
                        if !model.text.isEmpty {
                            Text(verbatim: model.text).font(.system(size: 13, design: .rounded)).textSelection(.enabled)
                        }
                    }
                }
            }
            if !model.hours.isEmpty {
                Chart(model.hours) {
                    LineMark(x: .value("Hour", $0.id), y: .value("°C", $0.temp))
                        .interpolationMethod(.catmullRom).foregroundStyle(.orange)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartXAxis {
                    AxisMarks(values: [0, 6, 12, 18]) { v in
                        AxisGridLine()
                        AxisValueLabel { if let i = v.as(Int.self), i < model.hours.count { Text(model.hours[i].label) } }
                    }
                }
                .frame(height: 110)
            }
            if (model.place != nil || model.link != nil) && !model.busy {
                HStack {
                    Spacer()
                    if let link = model.link {
                        Button { model.openShownLink() } label: { Label(Model.siteName(link), systemImage: "arrow.up.right.square") }
                            .controlSize(.small).help(link.absoluteString)
                    }
                    if model.place != nil {
                        Button { model.showPlaceOnMap() } label: { Label(Language.pick("Show on map", "Показати на карті"), systemImage: "map") }
                            .controlSize(.small)
                    }
                }
            }
        }
    }

    private func reportCard(_ report: BuildReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !report.taskId.isEmpty { Text(verbatim: "\(report.project) · #\(report.taskId)").font(.caption.bold()) }
            Label(report.ok ? Language.pick("Builder: ready", "Будівельник: готово") : Language.pick("Builder: not finished", "Будівельник: не завершено"),
                  systemImage: report.ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.orange)
            Fitting(limit: 300, follow: false) { Text(verbatim: report.text).font(.system(size: 12, design: .rounded)).textSelection(.enabled) }
            HStack {
                if !report.folder.isEmpty {
                    Button(Language.pick("Show folder", "Показати папку")) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: report.folder)]) }
                }
                Spacer()
                Button(Language.pick("Close", "Закрити")) { model.closeReport() }.buttonStyle(.borderedProminent).tint(.orange)
            }
            .controlSize(.small)
        }
    }

    private func noticeCard(_ notice: Notice) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if notice.urgent { UrgentBanner() }
            Label(notice.heading, systemImage: "bell.fill").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.orange)
            Text(verbatim: notice.title).font(.system(size: 14, weight: .medium, design: .rounded)).lineLimit(4).fixedSize(horizontal: false, vertical: true)
            Text(verbatim: notice.detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            HStack {
                if model.notices.count > 1 { Text("+\(model.notices.count - 1)").font(.system(size: 10)).foregroundStyle(.secondary) }
                Spacer()
                Button(Language.pick("Got it", "Зрозуміло")) { model.acknowledge() }.buttonStyle(.borderedProminent).tint(.orange).controlSize(.small)
            }
        }
    }

    private func characterOfferCard(_ o: CharacterOffer) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(Language.pick("A character", "Персонаж"), systemImage: "theatermasks").font(.system(size: 12, weight: .semibold, design: .rounded))
            switch o.stage {
            case .checking, .adding:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small); Text(o.stage == .checking ? Language.pick("Looking at every scene…", "Переглядаю кожну сцену…") : Language.pick("Adding…", "Додаю…")).font(.system(size: 12))
                    Spacer()
                    if o.stage == .checking { Button(Language.pick("Cancel", "Скасувати")) { model.characterOffer = nil }.controlSize(.small) }
                }
            case .ready:
                Text(verbatim: o.name).font(.system(size: 14, weight: .medium, design: .rounded))
                if !o.about.isEmpty { Text(verbatim: o.about).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(3) }
                Text(Language.pick("\(o.scenes) scenes, \(o.worn) things to wear. Its scripts only ever run shut away; its words shape who it is when you talk.\(o.replaces ? " It replaces your own \(o.id)." : "")",
                                   "Сцен: \(o.scenes), речей: \(o.worn). Його скрипти працюють лише ізольовано; його слова визначають, ким він є в розмові.\(o.replaces ? " Замінить вашого \(o.id)." : "")"))
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button(Language.pick("Attach as files", "Як файли")) { model.attachInstead() }.controlSize(.small)
                    Button(Language.pick("Not now", "Не зараз")) { model.characterOffer = nil }.controlSize(.small)
                    Button(Language.pick("Add", "Додати")) { model.addOfferedCharacter() }.buttonStyle(.borderedProminent).controlSize(.small)
                }
            case .added, .failed:
                Text(o.stage == .added ? Language.pick("\(o.name) is added. Choose it under Character in Settings.", "\(o.name) додано. Оберіть його в Налаштуваннях, у полі «Персонаж».")
                                       : Language.pick("Can't add it: ", "Не можу додати: ") + o.why)
                    .font(.system(size: 12)).lineLimit(4).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    if o.stage == .failed { Button(Language.pick("Attach as files", "Як файли")) { model.attachInstead() }.controlSize(.small) }
                    Button(Language.pick("Got it", "Зрозуміло")) { model.characterOffer = nil }.controlSize(.small)
                }
            }
        }
    }

    private var files: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(model.attachments.suffix(4), id: \.self) { path in
                HStack(spacing: 5) {
                    Image(systemName: "paperclip")
                    Text(verbatim: URL(fileURLWithPath: path).lastPathComponent).lineLimit(1).truncationMode(.middle).help(path)
                    Spacer(minLength: 0)
                    Button { model.detach(path) } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                }
                .font(.system(size: 12, design: .rounded))
            }
            if model.attachments.count > 4 {
                Text(Language.pick("and \(model.attachments.count - 4) more", "і ще \(model.attachments.count - 4)")).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            // One PDF or clip can also be opened in its own window (ToolWindows.swift); it then stops being attached.
            if model.attachments.count == 1, let path = model.attachments.first, let tool = ToolWindow.opens(path) {
                Button(tool.offer) { model.openTool?(tool, URL(fileURLWithPath: path)); model.detach(path) }.controlSize(.small).disabled(model.busy || model.presenting || model.sharedHolds)
            }
            actions(model.attachments.allSatisfy(Self.isPicture) ? TextAction.forPictures : TextAction.forFiles) { model.useFiles($0) }
            KeyField(model: model, placeholder: Language.pick("Type what to do, or hold Fn and talk", "Напишіть, що зробити, або утримуйте Fn і говоріть")) { model.sendTyped() }
        }
    }

    private static func isPicture(_ path: String) -> Bool {
        ["png", "jpg", "jpeg", "heic", "gif", "tiff", "webp"].contains((path as NSString).pathExtension.lowercased())
    }

    // Rows of up to three buttons.
    private func actions(_ list: [TextAction], _ run: @escaping (TextAction) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(stride(from: 0, to: list.count, by: 3)), id: \.self) { start in
                HStack(spacing: 5) {
                    ForEach(list[start..<min(start + 3, list.count)]) { action in Button(action.title) { run(action) } }
                }
            }
        }
        .controlSize(.small).disabled(model.busy)
    }

    private func clipCard(_ found: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Label(model.clipSelected ? Language.pick("Selected text, \(found.count) characters", "Виділений текст, символів: \(found.count)")
                      : Language.pick("Copied text, \(found.count) characters", "Скопійований текст, символів: \(found.count)"), systemImage: model.clipSelected ? "text.cursor" : "doc.on.clipboard")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                Spacer()
                Button { model.clip = nil; model.typed = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
            }
            Text(verbatim: String(found.prefix(300))).font(.system(size: 11, design: .monospaced)).lineLimit(4).foregroundStyle(.secondary)
            actions(TextAction.forText) { model.useClipboard($0) }
            KeyField(model: model, placeholder: Language.pick("Or type what to do with it", "Або напишіть, що з ним зробити")) { model.sendTypedAboutClip() }
            if !model.typing {   // no hint under the line while typing
                Text(Language.pick("Choose, type or say what to do with it. Nothing is sent before that.", "Оберіть, напишіть або скажіть, що з ним зробити. До того нічого не надсилається.")).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
    }

    private func screenshotCard(_ path: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(Language.pick("New screenshot", "Новий знімок екрана"), systemImage: "camera.viewfinder").font(.system(size: 12, weight: .semibold, design: .rounded))
            if let picture = NSImage(contentsOfFile: path) {
                Image(nsImage: picture).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 110)
            }
            HStack {
                Button(Language.pick("No thanks", "Не треба")) { model.dismissScreenshot() }
                Spacer()
                Button(Language.pick("Ask about this", "Запитати про нього")) { model.takeScreenshot() }.buttonStyle(.borderedProminent).tint(.orange)
            }
            .controlSize(.small)
            Text(Language.pick("Or just ask \"what's this?\" and I'll look at it.", "Або просто спитайте «що це?», і я подивлюся.")).font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }


    private var speechModelCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Language.pick("To hear you, I need Apple's on-device English speech model. It's a one-time download from Apple; its size isn't shown. Your voice stays on this Mac.",
                               "Щоб чути вас, мені потрібна модель українського мовлення від Apple. Її треба завантажити один раз; розмір не показано. Ваш голос залишається на цьому Mac."))
                .font(.system(size: 13, design: .rounded)).fixedSize(horizontal: false, vertical: true)
            if model.downloading { ProgressView(Language.pick("Downloading...", "Завантажую...")).controlSize(.small) }
            HStack {
                Button(Language.pick("Not now", "Не зараз")) { model.setWake(false); model.needsSpeechModel = false }.disabled(model.downloading)
                Spacer()
                Button(Language.pick("Download", "Завантажити")) { model.downloadSpeechModel() }
                    .buttonStyle(.borderedProminent).tint(.orange).disabled(model.downloading)
            }
            .controlSize(.small)
        }
    }
}

// No keyboard shortcuts here on purpose: approving always takes a click.
// Something urgent shown within the user's quiet times: a big "!", and the words below it, not spoken.
struct UrgentBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: "!").font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(.white)
                .frame(width: 34, height: 34).background(Circle().fill(.red))
            Text(Language.pick("Urgent", "Терміново")).font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(.red)
        }
    }
}

struct ApprovalCard: View {
    let model: Model
    let approval: Approval
    let waiting: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if approval.builder && !approval.taskId.isEmpty { Text(verbatim: "\(approval.project) · #\(approval.taskId)").font(.caption.bold()) }
            Text(approval.localDecision != nil ? approval.tool : (approval.builder ? Language.pick("The builder wants to use ", "Будівельник хоче скористатися: ") : approval.subagent ? Language.pick("A subagent wants to use ", "Субагент хоче скористатися: ") : Language.pick("May I use ", "Можна скористатися: ")) + approval.tool + "?")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
            if let preview = approval.preview {      // a look: exactly the picture that would be sent
                Image(nsImage: preview).resizable().aspectRatio(contentMode: .fit).frame(maxHeight: 130).clipShape(.rect(cornerRadius: 6))
                Text(Language.pick("This picture of your screen goes to Claude to answer.", "Цей знімок екрана піде до Claude для відповіді."))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if approval.unsandboxed {
                Label(Language.pick("Asks to run OUTSIDE the sandbox", "Просить запуск ПОЗА пісочницею"), systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(.red)
            }
            // As tall as the detail, up to a limit, then it scrolls: a short card is small.
            Fitting(limit: approval.preview == nil ? 190 : 90, follow: false) {
                Text(verbatim: approval.detail).font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(6)
            }
            .background(.black.opacity(0.08), in: .rect(cornerRadius: 8))
            if !approval.sessionRule.isEmpty {
                Text(verbatim: Language.pick("\"For session\" also allows: ", "«На сеанс» також дозволяє: ") + approval.sessionRule)
                    .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(3)
            }
            HStack {
                Button(Language.pick("Deny", "Відхилити")) { model.decide(approval, allow: false) }
                Spacer()
                if waiting > 0 { Text(Language.pick("+\(waiting) waiting", "ще \(waiting)")).font(.system(size: 10)).foregroundStyle(.secondary) }
                // Every button that allows waits out the pause after a game, not only "Allow once".
                TimelineView(.periodic(from: .now, by: 0.25)) { t in HStack {
                if !approval.freeable.isEmpty {
                    let action = Connectors.freeableActions.contains(approval.freeable)
                    Button(action ? Language.pick("Always", "Завжди") : Language.pick("Always (it says it only reads)", "Завжди (каже, що лише читає)")) { model.alwaysAllow(approval) }
                        .disabled(t.date < model.cardsWaitUntil)
                        .help(action ? Language.pick("From now on without asking, also when something private was read. It still asks after reading a web page, for words it overheard and in a turn of its own. Undo in Settings → Privacy.", "Надалі без запиту, також після приватного. Після вебсторінки, для випадково почутих слів і з власної ініціативи все одно запитає. Скасувати: Налаштування → Приватність.") : Language.pick("The connector marks this tool as only reading; Buddy can't check that. From now on without asking, until something private is read. Undo in Settings → Privacy.", "Конектор позначає цей інструмент як такий, що лише читає; Buddy не може це перевірити. Надалі без запиту, доки не прочитано приватне. Скасувати: Налаштування → Приватність."))
                }
                if !approval.sessionRule.isEmpty && approval.freeable.isEmpty {
                    Button(Language.pick("For session", "На сеанс")) { model.decide(approval, allow: true, session: true) }
                        .disabled(t.date < model.cardsWaitUntil)
                }
                if approval.choices.isEmpty {
                    Button(Language.pick("Allow once", "Дозволити раз")) { model.decide(approval, allow: true) }.buttonStyle(.borderedProminent).tint(.orange)
                        .disabled(t.date < model.cardsWaitUntil)
                }
                // The hand-over: each place it can open in is a button of its own, and the click is the approval.
                ForEach(approval.choices, id: \.self) { place in
                    Button(place == "app" ? Language.pick("Open in the Claude app", "Відкрити у програмі Claude") : Language.pick("Open in Terminal", "Відкрити в Терміналі")) {
                        model.decide(approval, allow: true, choice: place)
                    }
                    .buttonStyle(.borderedProminent).tint(.orange).disabled(t.date < model.cardsWaitUntil)
                }
                } }
            }
            .controlSize(.small)
        }
    }
}

struct QuestionCard: View {
    let model: Model
    let questions: Questions
    @StateObject private var form = Form()

    @MainActor final class Form: ObservableObject {
        @Published var picked: [String: Set<String>] = [:]
        @Published var typed: [String: String] = [:]
    }

    private func answer(_ q: Question) -> String {
        let own = (form.typed[q.text] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !own.isEmpty { return own }
        return q.options.filter { form.picked[q.text]?.contains($0) == true }.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if questions.builder && !questions.taskId.isEmpty { Text(verbatim: "\(questions.project) · #\(questions.taskId)").font(.caption.bold()) }
            if questions.builder { Label(Language.pick("The builder asks", "Будівельник питає"), systemImage: "hammer.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange) }
            Fitting(limit: 250, follow: false) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(questions.items) { q in
                        Text(verbatim: q.text).font(.system(size: 13, weight: .semibold, design: .rounded))
                        ForEach(q.options, id: \.self) { option in
                            Button {
                                var set = q.multi ? form.picked[q.text] ?? [] : []
                                if form.picked[q.text]?.contains(option) == true { set.remove(option) } else { set.insert(option) }
                                form.picked[q.text] = set
                            } label: {
                                Label { Text(verbatim: option) } icon: {
                                    Image(systemName: form.picked[q.text]?.contains(option) == true ? "checkmark.circle.fill" : "circle")
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        TextField(Language.pick("Or type your own answer", "Або напишіть свою відповідь"), text: Binding(get: { form.typed[q.text] ?? "" }, set: { form.typed[q.text] = $0 }))
                            .textFieldStyle(.roundedBorder)
                    }
                }
            }
            HStack {
                Button(Language.pick("Skip", "Пропустити")) { model.answer(questions, nil) }
                Spacer()
                Button(Language.pick("Send", "Надіслати")) {
                    model.answer(questions, Dictionary(questions.items.map { ($0.text, answer($0)) }, uniquingKeysWith: { first, _ in first }))
                }
                .buttonStyle(.borderedProminent).tint(.orange)
                .disabled(questions.items.contains { answer($0).isEmpty })
            }
            .controlSize(.small)
        }
    }
}
