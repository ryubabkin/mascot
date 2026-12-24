// Settings: every option lives here: right-click the mascot, then Settings.
// A sidebar of ten pages, each answering one question. This file has the pages' list, the view's state and the shared helpers; each page is in
// Settings+<Page>.swift. A text here says what happens when a choice is on; a second line only when it costs tokens,
// sends something off the Mac or would surprise. Folder, sticker, app, focus: one word each (docs/glossary.md).
import SwiftUI
import AppKit

final class MemoryForm: ObservableObject {
    @Published var preview: MemoryPreview?
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, character, voice, notifications, features, connections, claude, memory, privacy, advanced
    var id: String { rawValue }
    var title: String {
        switch self {
        case .general: Language.pick("General", "Загальне")
        case .character: Language.pick("Character", "Персонаж")
        case .voice: Language.pick("Voice", "Голос")
        case .notifications: Language.pick("Notifications", "Сповіщення")
        case .features: Language.pick("Features", "Можливості")
        case .connections: Language.pick("Connections", "Підключення")
        case .memory: Language.pick("Memory", "Пам’ять")
        case .claude: "Claude"
        case .privacy: Language.pick("Privacy", "Приватність")
        case .advanced: Language.pick("Advanced", "Додатково")
        }
    }
    var icon: String {
        switch self {
        case .general: "gearshape"; case .character: "face.smiling"; case .voice: "waveform"
        case .notifications: "bell"; case .features: "square.grid.2x2"; case .connections: "link"; case .memory: "brain"
        case .claude: "sparkles"; case .privacy: "hand.raised"; case .advanced: "wrench.and.screwdriver"
        }
    }
    // The page kept from last time, also one from before 1.7.2.
    static func kept(_ name: String) -> Self {
        Self(rawValue: name) ?? ["scenes": .character, "briefing": .notifications, "follows": .notifications, "news": .notifications, "interruptions": .notifications][name] ?? .general
    }
}

struct MemoryPreview: Identifiable {
    let id = UUID()
    let turn: Int
    let lines: [String]
}

struct SettingsView: View {
    @StateObject var memoryForm = MemoryForm()
    @ObservedObject var model: Model
    @AppStorage("judge") var judge = false
    @AppStorage("judgeFeedTitles") var judgeFeedTitles = false
    @StateObject var judgeForm = JudgeForm()
    @StateObject var city = CityForm()
    @StateObject var followForm = FollowForm()
    @StateObject var privateApps = PrivateAppsForm()
    @AppStorage("conversationModel") var conversationModel = "sonnet"
    @AppStorage("conversationAdvisor") var conversationAdvisor = "off"
    @AppStorage("builderAdvisor") var builderAdvisor = "opus"
    @AppStorage("peekAtScreen") var peekAtScreen = false
    @AppStorage("eyesFollow") var eyesFollow = true
    @AppStorage("calendarsOff") var calendarsOff = ""              // the calendars it does not read, the same way
    @AppStorage("holidayCalendars") var holidayCalendars = ""      // the ticked calendars' ids, a line each
    @AppStorage("followUp") var followUp = 60
    @AppStorage("speakTyped") var speakTyped = false
    @AppStorage("character") var characterPack = CharacterPack.defaultId
    @AppStorage("screenshotOffers") var screenshotOffers = false
    @AppStorage("hearMac") var hearMac = false
    @AppStorage("callKey") var callKey = CallKey.fn.rawValue
    @AppStorage("boardReminders") var boardReminders = "on"
    @AppStorage("boardMorning") var boardMorning = true
    @AppStorage("briefingTopics") var briefingTopicsKept = Data()      // read through Model.briefingTopics; here so the tab redraws
    @AppStorage("city") var weatherLocation = ""
    @AppStorage("weatherLooks") var weatherLooks = false
    @AppStorage("settingsTab") private var tab = SettingsPage.general.rawValue
    @AppStorage("maps") var maps = "google"
    @AppStorage("ownActionsSeen") var ownActionsSeen = false      // the switches of its own actions, shown once on General
    @AppStorage("builderModel") var builderModel = "sonnet"
    @AppStorage("debug") var debug = false
    @StateObject var setupFile = SetupFile()
    @MainActor final class SetupFile: ObservableObject { @Published var unwritable = false }
    @StateObject var picks = Picks()
    @MainActor final class Picks: ObservableObject {
        @Published var off = Connectors.off
        @Published var freed = Connectors.freed
        func askAgain(_ tool: String) { Connectors.askAgain(tool); freed = Connectors.freed }
        func free(_ tool: String) { Connectors.free(tool); freed = Connectors.freed }
        func refresh() { off = Connectors.off; freed = Connectors.freed }
    }
    @StateObject var hooks = Hooks()
    @MainActor final class Hooks: ObservableObject {
        @Published var installed = false
        @Published var problem = ""
        @Published var working = false
        func run(_ what: String) {
            guard !working else { return }
            working = true
            Task { let result = await CompanionSetup.run(what); installed = result.installed; problem = result.error; working = false }
        }
    }
    @StateObject var folders = Folders()
    @MainActor final class Folders: ObservableObject {
        @Published var all = BuilderFolders.all { didSet { UserDefaults.standard.set(all, forKey: "builderFolders") } }
    }
    // What macOS must still allow (Permissions.swift), read again whenever the app comes forward.
    @StateObject var permissions = PermissionsForm()
    @MainActor final class PermissionsForm: ObservableObject {
        @Published var missing = Permission.missing
        func refresh() { missing = Permission.missing }
        func ask(_ p: Permission) { Task { await p.ask(); refresh() } }
    }

    // Which folded lists are open, remembered between openings.
    @AppStorage("settingsOpen") private var open = ""
    @AppStorage("quietFrom") var quietFrom = 0
    @AppStorage("quietTo") var quietTo = 0
    @AppStorage("dailyTokens") var dailyTokens = Model.dailyTokensDefault
    @AppStorage("pace") var pace = 0.0      // its own pace of speaking up (Queue.swift); 0: not chosen yet
    @AppStorage("urgentAppear") var urgentAppear = true
    @AppStorage("language") var language = ""      // read so that labels follow a change of language
    // The chosen character's text: the name and voice fields and the text box all write the user's copy of it.
    final class WhoForm: ObservableObject {
        @Published var name = ""
        @Published var nameUk = ""
        @Published var text = ""
        @Published var saved = ""
        @Published var edited = false
        var id = ""      // the character the form was loaded for: what is typed is saved into that one
        init() { load() }
        // A name or voice saved keeps what is being typed in the text box.
        func load(keepingDraft: Bool = false) {
            let t = CharacterText.chosen
            id = CharacterText.chosenId
            name = t["name"]; nameUk = t["nameUk"]; saved = t.temperament; edited = t.header["temperament"] != nil
            if !keepingDraft { text = saved }
        }
    }
    @StateObject var who = WhoForm()
    func saveWho(_ change: (inout CharacterText) -> Void) { CharacterText.save(CharacterText.chosenId, change); who.load(keepingDraft: true) }
    // Into the character it was typed for, never into one picked meanwhile: each keeps its own name.
    func saveName() {
        let id = who.id
        guard let t = CharacterText.of(id), who.name != t["name"] || who.nameUk != t["nameUk"] else { return }
        CharacterText.save(id) { $0["name"] = who.name; $0["nameUk"] = who.nameUk }
        if id == CharacterText.chosenId { who.load(keepingDraft: true); model.sendPersona() }
    }
    func voiceChoice(_ key: String) -> Binding<String> {
        // The default is written out when the character's own text names another voice, or the copy couldn't undo it.
        let uk = key == "voiceUk", id = CharacterText.chosenId
        return Binding(get: { uk ? Speaker.characterVoiceUk : Speaker.characterVoice },
                       set: { v in
                           let own = CharacterText.base(id)?[key] ?? ""
                           saveWho { $0[key] = Speaker.written(v, over: own, ukrainian: uk) }; model.voiceChanged() })
    }
    private func isOpen(_ key: String) -> Bool { open.split(separator: ",").contains(Substring(key)) }
    private func setOpen(_ key: String, _ on: Bool) {
        var keys = Set(open.split(separator: ",").map(String.init)); if on { keys.insert(key) } else { keys.remove(key) }
        open = keys.sorted().joined(separator: ",")
    }
    // A long list, or what is rarely needed: folded under its title, which opens and closes it with a click.
    @ViewBuilder func fold<Content: View>(_ english: String, _ ukrainian: String, key: String, @ViewBuilder _ content: () -> Content) -> some View {
        Button { setOpen(key, !isOpen(key)) } label: {
            HStack(spacing: 6) {
                Image(systemName: isOpen(key) ? "chevron.down" : "chevron.right").font(.caption.weight(.semibold)).frame(width: 12)
                Text(Language.pick(english, ukrainian)).font(.subheadline.weight(.semibold))
                Spacer()
            }
            .foregroundStyle(.secondary).contentShape(Rectangle())
        }
        .buttonStyle(.plain).padding(.top, 6)
        if isOpen(key) { content() }
    }

    // A choice in Setup: written to the user's file, and the helper starts again with it.
    func change(_ key: String, _ value: Any) {
        setupFile.unwritable = !Setup.set(key, value)
        if !setupFile.unwritable { model.setupChanged() }
    }
    func pickFolder() -> String? {
        NSOpenPanel.folder()?.path
    }
    func reveal(_ file: URL) {
        if !FileManager.default.fileExists(atPath: file.path) { Setup.set("vault", Setup.string("vault")) }
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }
    func editInstructions() {
        let file = Setup.instructionsFile
        if !FileManager.default.fileExists(atPath: file.path) {
            try? FileManager.default.createDirectory(at: Setup.userFolder, withIntermediateDirectories: true)
            try? Data("- \n".utf8).write(to: file)
        }
        NSWorkspace.shared.open(file)
    }

    func saveJudgeKey() {
        guard !judgeForm.key.isEmpty else { return }
        judgeForm.failed = !JudgeKey.save(judgeForm.key)
        if !judgeForm.failed { judge = judgeForm.kept(on: judge); model.sendJudge() }
    }
    // A control's label with the one line under it.
    @ViewBuilder func label(_ title: String, _ note: String) -> some View { Text(verbatim: title); Text(verbatim: note) }
    // Everything that leaves the Mac, in full: one page for all of it.
    var privacyLink: some View {
        Link(Language.pick("Learn more about privacy", "Докладніше про приватність"), destination: URL(string: "https://github.com/ryubabkin/mascot/blob/main/docs/privacy.md")!)
    }
    // The settings file can't be read or written: shown wherever a choice is kept in it.
    @ViewBuilder var setupProblem: some View {
        if Setup.userFileBroken {
            status(Language.pick("The settings file can't be read, so \(Persona.name) can't start. Correct it: Advanced, Settings file.",
                                 "Файл налаштувань не читається, тож \(Persona.nameUk) не може запуститися. Виправте його: Додатково, Файл налаштувань."), problem: true)
        } else if setupFile.unwritable {
            status(Language.pick("The settings file can't be written. Nothing was changed.", "Файл налаштувань не вдалося записати. Нічого не змінено."), problem: true)
        }
    }

    // Claude Code's advisor: off, or a model at or above the session's own.
    func advisorPicker(_ choice: Binding<String>, main: String, fold key: String) -> some View {
        // A kept choice not offered beside this model shows as Off, as the helper leaves it out; it is kept for a weaker model.
        let offered = BuilderFolders.advisors(for: main)
        let shown = Binding(get: { offered.contains(choice.wrappedValue) ? choice.wrappedValue : "off" }, set: { choice.wrappedValue = $0 })
        return fold("More", "Більше", key: key) {
            Picker(selection: shown) {
                Text(Language.pick("Off", "Вимк.")).tag("off")
                ForEach(offered, id: \.self) { Text($0.capitalized).tag($0) }
            } label: {
                label(Language.pick("Advisor", "Порадник"), Language.pick("A stronger model Claude can ask. Slower, and uses more of your plan.",
                                                                          "Сильніша модель, з якою Claude може порадитися. Повільніше й витрачає більше."))
            }
            .pickerStyle(.segmented)
        }
    }
    // What needs the user's action (missing access, a problem) stays on screen.
    func status(_ text: String, problem: Bool = false) -> some View {
        Text(verbatim: text).font(.caption).foregroundStyle(problem ? Color.red : .secondary)
    }

    var body: some View {
        let page = SettingsPage.kept(tab)
        HStack(spacing: 0) {
            List(SettingsPage.allCases, selection: Binding(get: { page }, set: { if let p = $0 { tab = p.rawValue } })) { p in
                Label(p.title, systemImage: p.icon).tag(p)
            }
            .listStyle(.sidebar).frame(width: 190)
            Divider()
            SwiftUI.Form {
                switch page {
                case .general: generalPage
                case .character: characterPage
                case .voice: voicePage
                case .notifications: notificationsPage
                case .features: featuresPage
                case .connections: connectionsPage
                case .memory: memoryPage
                case .claude: claudePage
                case .privacy: privacyPage
                case .advanced: advancedPage
                }
            }
            .formStyle(.grouped)
            .id(page)      // each page from its top
        }
        .frame(minWidth: SettingsWindow.smallest.width, maxWidth: .infinity, minHeight: SettingsWindow.smallest.height, maxHeight: .infinity)
        .onAppear { permissions.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in permissions.refresh() }
    }
}
