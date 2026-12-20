// The assistant's settings that the helper shares: what ships with it (assistant/config/config.json) and the
// user's own choices (config.json in the app's data folder, written here by Settings → Setup and read
// by the helper, bridge/config.mjs). Nothing depends on a Claude Code setup or an Obsidian vault.
import AppKit

enum Setup {
    static let home = FileManager.default.homeDirectoryForCurrentUser.path

    // The data folder's name, also the logs' prefix (build.sh, CADataFolder).
    static let dataName = Bundle.main.object(forInfoDictionaryKey: "CADataFolder") as? String ?? "Buddy"
    // Tests get a folder of their own (check.sh), so they never read or write the real one.
    static var dataFolder: URL {
        if let own = ProcessInfo.processInfo.environment["CA_USER_FOLDER"], !own.isEmpty { return URL(fileURLWithPath: own, isDirectory: true) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appending(path: dataName, directoryHint: .isDirectory)
    }
    // Tests' logs go to their own folder too, so the real logs show only what the app did.
    static func log(_ name: String) -> URL {
        if let own = ProcessInfo.processInfo.environment["CA_USER_FOLDER"], !own.isEmpty { return URL(fileURLWithPath: own, isDirectory: true).appending(path: "log-\(name)") }
        let dir = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Logs/\(dataName)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions:0o700])
        return FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Logs/\(dataName)/\(name)")
    }
    static var userFolder: URL { dataFolder }
    static var profile: Profile { Profile(userFolder) }
    static var filmFolder: URL {
        if ProcessInfo.processInfo.environment["CA_USER_FOLDER"] != nil { return userFolder.appendingPathComponent("TestCache/Films") }
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(dataName + "/Films")
    }
    static func modelFolder(_ name: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(dataName)
        let profile = Profile(base)
        return profile.exists(profile.marker) ? profile.file(name) : base.appendingPathComponent(name)
    }
    static func prepareProfile(at root: URL) throws {
        try Profile(root).prepare()
        guard root == userFolder, ProcessInfo.processInfo.environment["CA_USER_FOLDER"] == nil else { return }
        let fm = FileManager.default, old = root.appendingPathComponent("films")
        if fm.fileExists(atPath:old.path), !fm.fileExists(atPath:filmFolder.path),
           (try? old.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) == false {
            try? fm.createDirectory(at:filmFolder.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try? fm.moveItem(at:old,to:filmFolder)
        }
        let cache = filmFolder
        FilmCache.io.async { _ = try? FilmCache.trim(cache) }
        let logs = log("usage.jsonl").deletingLastPathComponent()
        for name in ["usage.jsonl","usage-days.jsonl","ears.log","bridge.log","speech.log","selection.log"] {
            for ext in ["",".1"] {
                let from = logs.deletingLastPathComponent().appendingPathComponent(dataName + "-" + name + ext)
                if fm.fileExists(atPath:from.path) { try? fm.moveItem(at:from,to:logs.appendingPathComponent(name+ext)) }
            }
        }
    }
    static var userFile: URL { Setup.profile.file("config.json") }
    static var instructionsFile: URL { Setup.profile.file("instructions.md") }
    // The user's own notes on how new scenes should look and what they must never show; the scene writer and its critic read the file.
    static var artStyleFile: URL { Setup.profile.file("art-style.md") }
    static let longestArtStyle = 3000
    static var artStyle: String {
        get { String(((try? String(contentsOf: artStyleFile, encoding: .utf8)) ?? "").prefix(longestArtStyle)) }
        set {
            try? FileManager.default.createDirectory(at: userFolder, withIntermediateDirectories: true)
            try? Data(String(newValue.prefix(longestArtStyle)).utf8).write(to: artStyleFile, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: artStyleFile.path)
        }
    }
    static var helperFolder: String? { ProcessInfo.processInfo.environment["CA_BRIDGE_DIR"] ?? Bundle.main.object(forInfoDictionaryKey: "CABridgeDir") as? String }

    private static func read(_ url: URL?) -> [String: Any] { parsed(url) ?? [:] }
    private static func parsed(_ url: URL?) -> [String: Any]? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
    static let shipped: [String: Any] = read(helperFolder.map { URL(fileURLWithPath: $0).deletingLastPathComponent().appending(path: "assistant/config/config.json") })
    static var user: [String: Any] { read(userFile) }
    // Lists the app, the helper and the instructions must agree on (assistant/config/lists.json). The helper reads them;
    // the app's own types are checked against them by its self-tests.
    static let lists: [String: Any] = read(helperFolder.map { URL(fileURLWithPath: $0).deletingLastPathComponent().appending(path: "assistant/config/lists.json") })

    // Both files together, read at most once every few seconds: the board asks often.
    nonisolated(unsafe) private static var cached: (at: Date, all: [String: Any])?
    nonisolated(unsafe) private static var lastConfig: Date?
    static var all: [String: Any] {
        if let cached, Date().timeIntervalSince(cached.at) < 3 { return cached.all }
        let stamp = (try? userFile.resourceValues(forKeys:[.contentModificationDateKey]))?.contentModificationDate
        if let cached, stamp == lastConfig {
            self.cached = (Date(), cached.all)
            return cached.all
        }
        lastConfig = stamp
        let merged = merge(shipped, user)
        cached = (Date(), merged)
        return merged
    }

    // A block (`cloud`, `builder`, `around`…) is merged key by key, as the helper does (mergeConfig), so a user's
    // file can change one value in it and keep the rest of what ships.
    static func merge(_ base: [String: Any], _ over: [String: Any]) -> [String: Any] {
        var merged = base
        for (key, value) in over where !(value is NSNull) && (value as? String) != "" {
            if let inner = value as? [String: Any], let below = merged[key] as? [String: Any] { merged[key] = merge(below, inner) }
            else { merged[key] = value }
        }
        return merged
    }

    static func expand(_ path: String) -> String { path == "~" || path.hasPrefix("~/") ? home + path.dropFirst() : path }
    static func shorten(_ path: String) -> String { path == home || path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path }
    static func string(_ key: String) -> String { all[key] as? String ?? "" }
    static func strings(_ key: String) -> [String] { all[key] as? [String] ?? [] }

    // Writes one choice into the user's file (made on first use, readable only by the user). A file that is
    // there but can't be read (a typo after editing it by hand) is left alone: writing it would drop every other
    // choice in it, its closed places too.
    @discardableResult static func set(_ key: String, _ value: Any?) -> Bool {
        let there = FileManager.default.fileExists(atPath: userFile.path)
        guard var mine = there ? parsed(userFile) : [:] else { return false }
        mine[key] = value
        guard let data = try? JSONSerialization.data(withJSONObject: mine, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return false }
        try? FileManager.default.createDirectory(at: userFolder, withIntermediateDirectories: true)
        guard (try? data.write(to: userFile, options: .atomic)) != nil else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: userFile.path)
        cached = nil
        return true
    }

    // The user's file is there but doesn't parse (a typo after editing it by hand): the app runs on what ships, and
    // Settings says so.
    // Asked for on every redraw of Settings: parsed again only when the file changed.
    static var userFileBroken: Bool {
        let changed = (try? FileManager.default.attributesOfItem(atPath: userFile.path))?[.modificationDate] as? Date
        if let seen = brokenSeen, seen.changed == changed, seen.file == userFile { return seen.broken }
        let broken = changed != nil && parsed(userFile) == nil
        brokenSeen = (userFile, changed, broken)
        return broken
    }
    nonisolated(unsafe) private static var brokenSeen: (file: URL, changed: Date?, broken: Bool)?

    // A first launch: no notes folder chosen or welcomed yet (setup.sh may already have written other keys, such as node).
    static var isNew: Bool { user["vault"] == nil }

    static var notesFolder: String { expand(string("vault")) }
    // Made on first use, under the home folder only, with a ready-made skeleton: its own folder with Documents in it,
    // and the daily notes' folder (the helper does the same before Claude starts).
    static func ensureNotesFolder() {
        let folder = notesFolder
        guard !folder.isEmpty, folder.hasPrefix(home + "/"), !FileManager.default.fileExists(atPath: folder) else { return }
        let own = string("assistantFolder").isEmpty ? "Assistant" : string("assistantFolder"), daily = string("dailyFolder").isEmpty ? "Notes" : string("dailyFolder")
        for part in [own + "/Documents", daily] { try? FileManager.default.createDirectory(atPath: folder + "/" + part, withIntermediateDirectories: true) }
    }
    static var isVault: Bool { FileManager.default.fileExists(atPath: notesFolder + "/.obsidian") }
    static var boardFile: URL? {
        let notes = notesFolder, board = string("board")
        return notes.isEmpty || board.isEmpty ? nil : URL(fileURLWithPath: notes).appending(path: board)
    }
    static var hasLocalModel: Bool { all["local"] is [String: Any] }
    static var claudeCodeSettings: Bool { FileManager.default.fileExists(atPath: home + "/.claude/settings.json") }

    // A program by name: where the settings say, else the first of the usual places that has it.
    static func program(_ name: String, key: String? = nil) -> String? {
        let fm = FileManager.default
        if let key, case let chosen = expand(string(key)), !chosen.isEmpty, fm.isExecutableFile(atPath: chosen) { return chosen }
        let places = ["/opt/homebrew/bin", "/usr/local/bin", home + "/.local/bin", home + "/.claude/local"]
            + (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        return places.map { $0 + "/" + name }.first { fm.isExecutableFile(atPath: $0) }
    }
}

// The key that calls the assistant: held to talk, with Space to type. Fn by default; the others are for
// keyboards without Fn, or where macOS uses Fn for something else.
enum CallKey: String, CaseIterable {
    case fn, rightOption, rightCommand, rightControl, controlOption

    static var chosen: CallKey { CallKey(rawValue: UserDefaults.standard.string(forKey: "callKey") ?? "") ?? .fn }

    var name: String {
        switch self {
        case .fn: return "Fn"
        case .rightOption: return Language.pick("Right Option (⌥)", "Правий Option (⌥)")
        case .rightCommand: return Language.pick("Right Command (⌘)", "Правий Command (⌘)")
        case .rightControl: return Language.pick("Right Control (⌃)", "Правий Control (⌃)")
        case .controlOption: return "Control + Option (⌃⌥)"
        }
    }

    // macOS raises the Fn flag by itself while one of these is down (the arrows, Help, Home, End, the page keys,
    // forward delete, F1 to F20). A press of the flag during which one of them was down is not a call (FnGesture):
    // a held Right arrow in a video player, which sends no repeats there, opened the microphone.
    static let fnMates: [CGKeyCode] = [123, 124, 125, 126, 114, 115, 119, 116, 121, 117, 122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]

    // Is it down, and is any other modifier down with it (then it is part of a shortcut, not a call)?
    // flags: the modifier keys held; down(code): whether that key is held (61, 54 and 62 are the right
    // Option, Command and Control; 58, 55 and 59 the left ones).
    func state(flags: CGEventFlags, down: (CGKeyCode) -> Bool) -> (held: Bool, others: Bool) {
        let shift = flags.contains(.maskShift), command = flags.contains(.maskCommand), control = flags.contains(.maskControl), option = flags.contains(.maskAlternate)
        switch self {
        case .fn: return (flags.contains(.maskSecondaryFn), shift || command || control || option)
        case .rightOption: return (down(61), shift || command || control || down(58))
        case .rightCommand: return (down(54), shift || control || option || down(55))
        case .rightControl: return (down(62), shift || command || option || down(59))
        case .controlOption: return (control && option, shift || command)
        }
    }
}

// Every setting kept in UserDefaults, with its default, in one place. Registered at launch, so a read
// anywhere gets the same default; a new setting is added here first.
enum Prefs {
    static let defaults: [String: Any] = [
        // Voice
        "speak": true, "speechSpeed": 1.0, "wake": false, "followUp": 60.0, "whisper": true, "speakTyped": false,
        "fnKey": true, "callKey": CallKey.fn.rawValue,
        // Features
        "dueAlerts": true, "meetingLead": 5, "nudges": true, "taskAlerts": true, "sayTitles": true,
        "screenshotOffers": false, "lookAtScreen": true, "hearMac": false, "lookModel": "sonnet", "selectedText": true, "maps": "google", "city": "",
        "boardShown": true, "urgentAppear": true, "boardReminders": "on", "builderModel": "sonnet", "builderAdvisor": "opus", "conversationAdvisor": "off",
        // Character
        "character": "octopus", "conversationModel": "sonnet", "performances": true, "weatherLooks": false, "peekAtScreen": false, "eyesFollow": true,
        // Settings window, debug
        "settingsOpen": "general", "debug": false,
    ]
    // Switches the user made always-on: what an older version stored for them no longer counts. A test
    // still sets them through the argument domain, which this leaves alone.
    static let retired = ["speak", "fnKey", "performances", "dueAlerts", "meetingLead", "sayTitles", "taskAlerts", "nudges", "selectedText", "lookAtScreen", "boardShown"]
    static func register(_ store: UserDefaults = .standard) {
        for key in retired { store.removeObject(forKey: key) }
        store.register(defaults: defaults)
    }
}
