// Settings: every option lives here: right-click the mascot, then Settings, the only thing in that menu.
// The view's state and shared helpers; each tab, and each category of the Settings tab, is in Settings+<Tab>.swift.
import SwiftUI
import AppKit

final class MemoryForm: ObservableObject {
    @Published var preview: MemoryPreview?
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
    @StateObject var privateApps = PrivateAppsForm()
    @AppStorage("conversationModel") var conversationModel = "sonnet"
    @AppStorage("conversationAdvisor") var conversationAdvisor = "off"
    @AppStorage("builderAdvisor") var builderAdvisor = "opus"
    @AppStorage("peekAtScreen") var peekAtScreen = false
    @AppStorage("eyesFollow") var eyesFollow = true
    @AppStorage("holidayCalendars") var holidayCalendars = ""      // the ticked calendars' ids, a line each
    @AppStorage("followUp") var followUp = 60
    @AppStorage("speakTyped") var speakTyped = false
    @AppStorage("whisper") var whisper = true
    @AppStorage("earlyWhisper") var earlyWhisper = false
    @AppStorage("character") var characterPack = CharacterPack.defaultId
    @AppStorage("screenshotOffers") var screenshotOffers = false
    @AppStorage("hearMac") var hearMac = false
    @AppStorage("lookModel") var lookModel = "sonnet"
    @AppStorage("callKey") var callKey = CallKey.fn.rawValue
    @AppStorage("boardReminders") var boardReminders = "normal"
    @AppStorage("boardMorning") var boardMorning = true
    @AppStorage("briefingTopics") var briefingTopicsKept = Data()      // read through Model.briefingTopics; here so the tab redraws
    @AppStorage("city") var weatherLocation = ""
    @AppStorage("weatherLooks") var weatherLooks = false
    @AppStorage("settingsTab") private var tab = "settings"
    @AppStorage("maps") var maps = "google"
    @AppStorage("builderModel") var builderModel = "sonnet"
    @AppStorage("debug") var debug = false
    @StateObject var setupFile = SetupFile()
    @MainActor final class SetupFile: ObservableObject { @Published var unwritable = false }
    @StateObject var picks = Picks()
    @MainActor final class Picks: ObservableObject {
        @Published var off = Connectors.off
        @Published var freed = Connectors.freed
        func setOff(_ key: String, _ isOff: Bool) { Connectors.set(off: key, isOff); off = Connectors.off }
        func askAgain(_ tool: String) { Connectors.askAgain(tool); freed = Connectors.freed }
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

    // A category: collapsed or open, remembered between openings. General starts open.
    @AppStorage("settingsOpen") private var open = "general"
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
    func category<Content: View>(_ english: String, _ ukrainian: String, key: String, @ViewBuilder _ content: () -> Content) -> some View {
        Section(isExpanded: Binding(get: { isOpen(key) }, set: { setOpen(key, $0) })) { content() } header: {
            Button { setOpen(key, !isOpen(key)) } label: {
                HStack { Text(Language.pick(english, ukrainian)).font(.headline); Spacer() }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
    // A long list or text inside a category: folded under its title, which opens and closes it with a click.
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
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url?.path : nil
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
        let ok = JudgeKey.save(judgeForm.key)
        judgeForm.failed = !ok
        if ok { judgeForm.saved = true; judgeForm.key = ""; model.sendJudge() }
    }
    func subhead(_ title: String) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 6)
    }
    // An explanation shows as a tooltip on its control, not as text under it.
    func tip(_ english: String, _ ukrainian: String) -> String { Language.pick(english, ukrainian) }

    // Claude Code's advisor: off, or a model at or above the session's own.
    func advisorPicker(_ choice: Binding<String>, main: String, _ help: String) -> some View {
        // A kept choice not offered beside this model shows as Off, as the helper leaves it out; it is kept for a weaker model.
        let offered = BuilderFolders.advisors(for: main)
        let shown = Binding(get: { offered.contains(choice.wrappedValue) ? choice.wrappedValue : "off" }, set: { choice.wrappedValue = $0 })
        return Picker(Language.pick("Advisor", "Порадник"), selection: shown) {
            Text(Language.pick("Off", "Вимк.")).tag("off")
            ForEach(offered, id: \.self) { Text($0.capitalized).tag($0) }
        }
        .pickerStyle(.segmented)
        .help(help)
    }
    // What needs the user's action (missing access, a problem) stays on screen.
    func status(_ text: String, problem: Bool = false) -> some View {
        Text(verbatim: text).font(.caption).foregroundStyle(problem ? Color.red : .secondary)
    }

    // The language switch, then Setup, General, Buddy, Features and Advanced, each opened or closed with a click.
    var body: some View {
        TabView(selection: $tab) {
            // A label as long as "Налаштування" puts the whole bar in macOS's overflow menu, however wide the window:
            // the Ukrainian tab names stay short.
            settingsTab.tabItem { Text(Language.pick("Settings", "Основне")) }.tag("settings")
            briefingTab.tabItem { Text(Language.pick("Briefing", "Огляд")) }.tag("briefing")
            scenesTab.tabItem { Text(Language.pick("Scenes", "Сцени")) }.tag("scenes")
            followsTab.tabItem { Text(Language.pick("Follows", "Підписки")) }.tag("follows")
            knowsTab.tabItem { Text(Language.pick("Memory", "Пам'ять")) }.tag("memory")
        }
        // Another tab's form comes in at the window's height: the window fits it (its frame posts no change of its own).
        .onChange(of: tab) { NotificationCenter.default.post(name: .settingsTabShown, object: nil) }
        .padding(.top, 8)
        .frame(width: SettingsWindow.width)
        .onAppear { permissions.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in permissions.refresh() }
    }
}

// Each tab's form scrolls; the window takes the height of what is open in it, up to the screen's (SettingsWindow.fit).
struct Fitted: ViewModifier {
    func body(content: Content) -> some View { content.frame(minHeight: 120) }
}
