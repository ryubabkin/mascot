import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // Which watches "stop watching <words>" means: by their title, address or folder, any word of
    // three letters or more ("download" also finds the Downloads folder).
    static func watchMatches(_ w: Watch, _ words: String) -> Bool {
        let hay = (w.title + " " + w.target + " " + w.words).lowercased()
        let wanted = words.lowercased().split { !$0.isLetter && !$0.isNumber }.map { String($0.prefix(max(3, $0.count - 2))) }.filter { $0.count >= 3 }
        return !wanted.isEmpty && wanted.allSatisfy { hay.contains($0) }
    }
    func stopWatch(_ id: UUID) { watches.removeAll { $0.id == id }; watchesChanged() }
    func watchList() -> String {
        watches.isEmpty ? Language.pick("I'm not watching anything.", "Зараз ні за чим не стежу.")
            : Language.pick("I'm watching for ", "Стежу за: ") + watches.map(\.title).joined(separator: "; ") + "."
    }
    @discardableResult func startWatch(_ wanted: Watch, now: Date, typed: Bool = false) -> (ok: Bool, line: String) {
        guard watches.count < Watch.most else { return (false, Language.pick("I'm already watching too many things.", "Я вже стежу за забагатьма речами.")) }
        guard BuilderFolders.fits(wanted.target), listFolder(wanted.target) != nil else { return (false, Language.pick("I can't look in that folder.", "Я не можу дивитися в цю папку.")) }
        watches.append(wanted); watchesChanged(); if !typed { pausePastime(now: Date()) }      // typed: from Settings (addFollow)
        return (true, Language.pick("I'll tell you about \(wanted.title).", "Повідомлю про \(wanted.title)."))
    }
    func watchTool(_ args: [String: Any]) -> (Bool, String) {
        let string = { (key: String) in (args[key] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        let now = Date(), hours = min(Watch.longest / 3600, max(1, (args["hours"] as? NSNumber)?.doubleValue ?? Watch.usualLife / 3600))
        var made = Watch(kind: .file, target: "", since: now, ends: now.addingTimeInterval(hours * 3600))
        made.words = String(string("words").prefix(100))
        switch string("action") {
        case "file":
            let folder = string("folder")
            made.target = folder.isEmpty || folder.lowercased() == "downloads" ? downloadsFolder : (folder as NSString).expandingTildeInPath
        case "list": return (true, watchList())
        case "stop":
            let which = string("which")
            if !which.isEmpty {
                let found = watches.filter { Self.watchMatches($0, which) }
                guard !found.isEmpty else { return (false, "No watch matches that.") }
                watches.removeAll { w in found.contains { $0.id == w.id } }; watchesChanged()
                return (true, "Stopped watching for " + found.map(\.title).joined(separator: "; ") + ".")
            }
            watches = []; watchesChanged(); return (true, "All watches stopped.")
        default: return (false, "That isn't a watch action.")
        }
        let done = startWatch(made, now: now)
        return (done.ok, done.line)
    }
    // Pages were followed here before 1.5: their words, kept beside the list, are read once to move with them.
    func watchesChanged() {
        arriving = arriving.filter { key, _ in watches.contains { $0.id == key } }
        guard let watchFile else { return }
        Store.save(watches.map { var w = $0; w.baseline = nil; return w }, to: watchFile)
        if !watches.contains(where: { $0.kind == .page }) { try? FileManager.default.removeItem(at: Self.baselineFolder(watchFile)) }
    }
    static func baselineFolder(_ watchFile: URL) -> URL {
        watchFile.deletingLastPathComponent().appending(path: watchFile.deletingPathExtension().lastPathComponent + "-pages", directoryHint: .isDirectory)
    }
    func loadWatches(now: Date = Date()) {
        guard let watchFile, let kept = Store.load([Watch].self, from: watchFile) else { return }
        watches = Array(kept.filter { $0.ends > now && ($0.kind == .file || Watch.allowedPage($0.target) != nil) }.prefix(Watch.most))
        let folder = Self.baselineFolder(watchFile)
        for i in watches.indices where watches[i].kind == .page && watches[i].baseline == nil {      // kept inside the list before 1.4.3
            if let data = try? Data(contentsOf: folder.appending(path: "\(watches[i].id.uuidString).txt")) { watches[i].baseline = String(decoding: data, as: UTF8.self) }
        }
    }
    // It tells once, then the watch is over.
    func report(_ watch: Watch, _ title: String, detail: String = "") {
        watches.removeAll { $0.id == watch.id }; watchesChanged()
        waitingNotices.append(Notice(id: "watch|\(watch.id)", heading: Language.pick("Watching", "Стежу"), title: title, detail: detail))
    }
    // Called a few times a second.
    func runWatches(now: Date) {
        guard !watches.isEmpty else { return }
        for watch in watches where now >= watch.ends {
            report(watch, Language.pick("Nothing came of watching for \(watch.title). I've stopped.", "Так і не дочекався: \(watch.title). Більше не стежу."))
        }
        let lookAtFiles = now.timeIntervalSince(filesLooked) >= Watch.fileEvery
        if lookAtFiles { filesLooked = now }
        for watch in watches where watch.kind == .file {
            guard lookAtFiles, let files = listFolder(watch.target) else { continue }
            do {
                let came = watch.arrivals(files)
                // Done only when its size held still between two looks.
                let before = arriving[watch.id] ?? [:]
                if let done = came.first(where: { before[$0.name] == $0.size }) {
                    report(watch, Language.pick("\(done.name) is here.", "\(done.name) вже тут."), detail: (watch.target as NSString).abbreviatingWithTildeInPath)
                } else { arriving[watch.id] = Dictionary(came.map { ($0.name, $0.size) }, uniquingKeysWith: { a, _ in a }) }
            }
        }
    }
}
