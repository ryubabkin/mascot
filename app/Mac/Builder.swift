// The builder as the app sees it: the folders it may work in, what it is doing, and its report. The
// work itself is done by a second Claude Code agent in the helper (bridge/builder.mjs).
import AppKit

// Folders the user added in Settings. The builder works nowhere else.
enum BuilderFolders {
    static let most = 12
    static var all: [String] { UserDefaults.standard.stringArray(forKey: "builderFolders") ?? [] }
    static var model: String { let m = UserDefaults.standard.string(forKey: "builderModel") ?? ""; return ["opus", "fable"].contains(m) ? m : "sonnet" }
    static var advisor: String { let a = UserDefaults.standard.string(forKey: "builderAdvisor") ?? "opus"; return ["off", "opus", "fable"].contains(a) ? a : "opus" }

    // The advisor models offered beside a session's own model: only those at or above it (Claude Code ignores one below).
    static func advisors(for main: String) -> [String] {
        let strength = ["haiku": 0, "sonnet": 1, "opus": 2, "fable": 3]
        return ["opus", "fable"].filter { (strength[$0] ?? 0) >= (strength[main] ?? 3) }
    }

    // A real folder inside the home folder, but not the home folder, hidden ones or Library.
    static func fits(_ path: String, home: String = FileManager.default.homeDirectoryForCurrentUser.path(percentEncoded: false)) -> Bool {
        let root = home.hasSuffix("/") ? String(home.dropLast()) : home
        guard path.hasPrefix(root + "/") else { return false }
        let parts = path.dropFirst(root.count + 1).split(separator: "/")
        return !parts.isEmpty && !parts.contains { $0.hasPrefix(".") } && parts.first != "Library"
    }

    static func adding(_ path: String, to folders: [String]) -> [String] {
        let clean = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        return folders.contains(clean) || !fits(clean) || folders.count >= most ? folders : folders + [clean]
    }

    @MainActor static func choose() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.allowsMultipleSelection = false
        panel.prompt = Language.pick("Let the builder work here", "Дозволити тут працювати")
        return panel.runModal() == .OK ? panel.url?.path(percentEncoded: false) : nil
    }
}

struct Build: Equatable, Identifiable {
    var id = ""
    var project: String
    var model: String
    var since: Date
    var step = ""
    func minutes(_ now: Date) -> Int { Int(now.timeIntervalSince(since) / 60) }
}

struct BuildReport: Equatable {
    var taskId: String
    var completed = Date()
    var ok: Bool
    var project: String
    var folder: String          // where the changed files are
    var branch: String          // empty when it worked in the folder itself
    var summary: String
    var files: [String]
    var more: Int
    var listed: Bool            // the changed files could be listed
    var dirty: Bool             // the original had uncommitted changes, which the copy doesn't have
    var cost: Double

    init(_ m: [String: Any]) {
        taskId = m["taskId"] as? String ?? ""
        ok = m["event"] as? String == "done"
        project = m["project"] as? String ?? ""; folder = m["folder"] as? String ?? ""; branch = m["branch"] as? String ?? ""
        summary = m["summary"] as? String ?? ""; files = m["files"] as? [String] ?? []; more = m["more"] as? Int ?? 0
        listed = m["listed"] as? Bool ?? false; dirty = m["dirty"] as? Bool ?? false; cost = (m["cost"] as? NSNumber)?.doubleValue ?? 0
    }

    var text: String {
        var parts = [summary.trimmingCharacters(in: .whitespacesAndNewlines)]
        if listed {
            parts.append(files.isEmpty ? Language.pick("No files changed.", "Файли не змінено.")
                : Language.pick("Changed files:\n", "Змінені файли:\n") + files.joined(separator: "\n") + (more > 0 ? "\n+\(more)" : ""))
        }
        if !branch.isEmpty { parts.append(Language.pick("The changes are in a separate copy, on branch \(branch). Nothing is committed or merged.", "Зміни в окремій копії, гілка \(branch). Нічого не закомічено й не злито.")) }
        else { parts.append(Language.pick("It worked in the folder itself.", "Він працював у самій папці.")) }
        if dirty { parts.append(Language.pick("Your uncommitted changes were not in the copy.", "Ваших незакомічених змін у копії не було.")) }
        if cost > 0 { parts.append(Language.pick(String(format: "Cost estimate: $%.2f", cost), String(format: "Орієнтовна вартість: $%.2f", cost))) }
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

