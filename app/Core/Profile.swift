import Foundation
import CryptoKit

// A single writer at launch. No UI, helper or background work has started yet.
struct Profile {
    let root: URL
    let paths: [String: String]
    private let fm = FileManager.default
    static let map: [String: String] = {
        guard let file = Bundle.main.url(forResource: "storage", withExtension: "json"),
              let bytes = try? Data(contentsOf: file), let table = try? JSONDecoder().decode([String:String].self, from: bytes)
        else { fatalError("Buddy is missing its profile layout") }
        return table
    }()
    init(_ root: URL, paths: [String:String] = Profile.map) { self.root = root; self.paths = paths }
    var personal: URL { root.appendingPathComponent("Personal") }
    var backups: URL { root.appendingPathComponent("Backups") }
    var marker: URL { root.appendingPathComponent(".storage-v1") }
    var journal: URL { root.appendingPathComponent(".moving-v1") }
    var pending: URL { root.appendingPathComponent(".restore-v1") }
    var library: URL { personal.appendingPathComponent("Library") }
    func file(_ name: String, _ id: String = "") -> URL {
        let key = paths[name] ?? "State/" + name
        return root.appendingPathComponent(key.replacingOccurrences(of: "{id}", with: id))
    }
    struct Failure: LocalizedError {
        let reason: String
        init(_ reason: String) { self.reason = reason }
        var errorDescription: String? { reason }
    }
    func exists(_ u: URL) -> Bool { fm.fileExists(atPath: u.path) }
    func directory(_ u: URL) throws {
        try fm.createDirectory(at: u, withIntermediateDirectories: true, attributes: [.posixPermissions:0o700])
        guard try u.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else { throw Failure("Linked profile folder: " + u.lastPathComponent) }
    }
    private func write<T: Encodable>(_ value: T, to file: URL) throws {
        try JSONEncoder().encode(value).write(to: file, options: .atomic)
    }
    // A journal entry is always relative to the profile and checked against the
    // layout before use. Never replace a file even during interrupted recovery.
    private struct Move: Codable { let from: String; let to: String }
    private func plan() throws -> [Move] {
        var moves: [Move] = []
        let suffixes = ["sketchbook":".json", "character-overrides":".character.md", "made-worn":""]
        for name in try fm.contentsOfDirectory(atPath: root.path).sorted() {
            let leaf = root.appendingPathComponent(name)
            if let suffix = suffixes[name] {
                try directory(leaf)
                for file in try fm.contentsOfDirectory(atPath: leaf.path) where file.hasSuffix(suffix) {
                    let id = String(file.dropLast(suffix.count))
                    guard id.range(of: "^[a-z0-9-]{1,30}$", options: .regularExpression) != nil else { continue }
                    moves.append(Move(from:name + "/" + file, to:paths[name]!.replacingOccurrences(of:"{id}",with:id)))
                }
            } else if let path = paths[name] {
                moves.append(Move(from:name, to:path))
            } else if name.hasPrefix("boredom-") && name.hasSuffix(".json") {
                moves.append(Move(from:name, to:"State/" + name))
            }
        }
        return moves
    }
    private func rollback(_ moves: [Move]) throws {
        for m in moves.reversed() {
            guard !m.from.contains(".."), !m.to.contains(".."), !m.from.hasPrefix("/"), !m.to.hasPrefix("/"),
                  ["State","Configuration","Models","Personal","Backups"].contains(String(m.to.split(separator:"/").first ?? "")) else { throw Failure("Invalid migration journal") }
            let a = root.appendingPathComponent(m.from), b = root.appendingPathComponent(m.to)
            if !exists(a) && exists(b) { try fm.moveItem(at:b,to:a) }
            guard exists(a) else { throw Failure("Incomplete profile migration: " + m.from) }
        }
        if exists(journal) { try fm.removeItem(at: journal) }
    }
    func prepare(interruptAfter: Int? = nil) throws {
        try directory(root)
        if exists(marker), (try? Data(contentsOf:marker)) != Data("1".utf8) { throw Failure("Unsupported storage version") }
        if exists(journal) {
            if exists(marker) { try fm.removeItem(at:journal) }
            else { try rollback(JSONDecoder().decode([Move].self, from: Data(contentsOf:journal))) }
        }
        for folder in ["Personal","Configuration","State","Models","Backups","Personal/Memory","Personal/Instructions","Personal/Library"] {
            try directory(root.appendingPathComponent(folder))
        }
        if !exists(marker) {
            let moves = try plan()
            for m in moves where exists(root.appendingPathComponent(m.to)) {
                throw Failure("Both old and new files exist for " + m.from + ". Nothing was replaced.")
            }
            // Preserve the small originals independently of the live files.
            // Large model directories move by rename and are covered by the journal.
            let backup = backups.appendingPathComponent("Before-layout-" + UUID().uuidString)
            for m in moves where !m.to.hasPrefix("Models/") && !m.to.hasPrefix("Backups/") {
                let copy = backup.appendingPathComponent(m.from)
                try directory(copy.deletingLastPathComponent())
                try fm.copyItem(at: root.appendingPathComponent(m.from), to:copy)
            }
            try write(moves, to:journal)
            do {
                for (number,m) in moves.enumerated() {
                    let from = root.appendingPathComponent(m.from), to = root.appendingPathComponent(m.to)
                    try directory(to.deletingLastPathComponent())
                    try fm.moveItem(at:from,to:to)
                    if number == interruptAfter { throw Failure("Interrupted migration test") }
                }
                try write(1,to:marker)
            } catch { try rollback(moves); throw error }
            try? fm.removeItem(at:journal)
            for old in ["character-overrides","sketchbook","made-worn"] {
                let folder = root.appendingPathComponent(old)
                if (try? fm.contentsOfDirectory(atPath:folder.path))?.isEmpty == true { try? fm.removeItem(at:folder) }
            }
        }
        for name in ["characters","private-tools"] { try directory(file(name)) }
        try applyPending()
        for folder in ["Memory","Instructions","Features"] { try directory(personal.appendingPathComponent(folder)) }
        // The old catalogue contains absolute paths. Keep it usable until Node refreshes it.
        let catalogue = file("scripted-characters.json")
        if let data = try? Data(contentsOf:catalogue), var rows = try? JSONSerialization.jsonObject(with:data) as? [[String:Any]] {
            let before = root.appendingPathComponent("characters").path + "/"
            var changed = false
            for i in rows.indices {
                if let path = rows[i]["folder"] as? String, path.hasPrefix(before) {
                    rows[i]["folder"] = file("characters").appendingPathComponent(String(path.dropFirst(before.count))).path
                    changed = true
                }
            }
            if changed { try JSONSerialization.data(withJSONObject:rows).write(to:catalogue,options:.atomic) }
        }
    }

    // Portable snapshots contain only personal files. Inspect directory entries
    // ourselves: no archive paths or symlinks are trusted during import.
    private func inventory(_ base: URL) throws -> [String:String] {
        var result = [String:String](), total = 0
        func visit(_ dir: URL, _ prefix: String, _ depth: Int) throws {
            guard depth < 24 else { throw Failure("Profile is nested too deeply") }
            for url in try fm.contentsOfDirectory(at:dir, includingPropertiesForKeys:nil) {
                if url.lastPathComponent == ".DS_Store" { continue }
                let info = try url.resourceValues(forKeys:[.isSymbolicLinkKey,.isDirectoryKey,.isRegularFileKey,.fileSizeKey])
                guard info.isSymbolicLink != true else { throw Failure("Linked files cannot be imported") }
                let key = prefix + url.lastPathComponent
                if info.isDirectory == true { try visit(url,key+"/",depth+1); continue }
                total += info.fileSize ?? 0
                guard info.isRegularFile == true, total <= 512*1024*1024, result.count < 30000 else { throw Failure("Invalid or oversized profile") }
                result[key] = Data(SHA256.hash(data:try Data(contentsOf:url, options:.mappedIfSafe))).base64EncodedString()
            }
        }
        try visit(base,"",0)
        return result
    }
    private func verify(_ folder: URL) throws {
        let index = folder.appendingPathComponent("Buddy-v1.json"), data = folder.appendingPathComponent("Personal")
        for u in [folder,index,data] {
            let v = try u.resourceValues(forKeys:[.isSymbolicLinkKey,.isDirectoryKey,.isRegularFileKey])
            guard v.isSymbolicLink != true, (u == index ? v.isRegularFile : v.isDirectory) == true else { throw Failure("Invalid backup entry") }
        }
        guard try index.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max < 8_000_000,
              try JSONDecoder().decode([String:String].self,from:Data(contentsOf:index)) == inventory(data),
              try data.appendingPathComponent("Characters").resourceValues(forKeys:[.isDirectoryKey]).isDirectory == true,
              try data.appendingPathComponent("Library").resourceValues(forKeys:[.isDirectoryKey]).isDirectory == true
        else { throw Failure("Backup verification failed") }
    }
    @discardableResult func export(to parent: URL) throws -> URL {
        let dest = parent.resolvingSymlinksInPath().path + "/"
        guard !dest.hasPrefix(personal.resolvingSymlinksInPath().path + "/") else { throw Failure("Choose a folder outside Personal") }
        let temp = parent.appendingPathComponent(".export-" + UUID().uuidString)
        try directory(temp)
        defer { if exists(temp) { try? fm.removeItem(at:temp) } }
        let digest = try inventory(personal)
        let copied = temp.appendingPathComponent("Personal")
        // APFS clones share unchanged blocks without sharing later writes.
        if clonefile(personal.path,copied.path,0) != 0 {
            try fm.copyItem(at:personal,to:copied)
        }
        try write(digest,to:temp.appendingPathComponent("Buddy-v1.json"))
        try verify(temp)
        let out = parent.appendingPathComponent("Buddy-" + ISO8601DateFormatter().string(from:Date()).replacingOccurrences(of:":",with:"-") + "-" + UUID().uuidString.prefix(6))
        try fm.moveItem(at:temp,to:out)
        return out
    }
    enum Restore: Codable {
        case all, memory, character(String), preferences(String)
        var paths: [String] {
            switch self {
            case .all: return []
            case .memory: return ["Memory"]
            case .character(let id): return ["Characters/" + id, "Library/" + id]
            case .preferences(let id): return ["Library/" + id + "/Preferences.md"]
            }
        }
        func validate(in personal: URL) throws {
            switch self {
            case .character(let id), .preferences(let id):
                guard id.range(of:"^[a-z0-9-]{1,30}$", options:.regularExpression) != nil else { throw Failure("Invalid character") }
            default: break
            }
            if !paths.isEmpty && !paths.contains(where:{ FileManager.default.fileExists(atPath:personal.appendingPathComponent($0).path) }) {
                throw Failure("No matching data in this backup")
            }
        }
    }
    func stage(_ source: URL, selection: Restore = .all) throws {
        try verify(source)
        let temp = root.appendingPathComponent(".import-" + UUID().uuidString)
        try directory(temp)
        defer { if exists(temp) { try? fm.removeItem(at:temp) } }
        for item in ["Personal","Buddy-v1.json"] {
            try fm.copyItem(at:source.appendingPathComponent(item), to:temp.appendingPathComponent(item))
        }
        try verify(temp)
        try selection.validate(in:temp.appendingPathComponent("Personal"))
        try write(selection,to:temp.appendingPathComponent("selection.json"))
        try fm.moveItem(at:temp,to:pending)
    }
    private func applyPending() throws {
        guard exists(pending) else { return }
        // Move the request out of the automatic path first. A crash can never
        // cause the next launch to exchange the two folders a second time.
        let incoming = backups.appendingPathComponent("Restore-" + UUID().uuidString)
        try fm.moveItem(at:pending,to:incoming)
        try verify(incoming)
        try export(to:backups)
        var next = incoming.appendingPathComponent("Personal")
        let selection = try JSONDecoder().decode(Restore.self,from:Data(contentsOf:incoming.appendingPathComponent("selection.json")))
        try selection.validate(in:next)
        if !selection.paths.isEmpty {
            let merged = incoming.appendingPathComponent("Merged")
            try fm.copyItem(at:personal,to:merged)
            for path in selection.paths {
                let original = next.appendingPathComponent(path), output = merged.appendingPathComponent(path)
                guard exists(original) else { continue }
                if exists(output) { try fm.removeItem(at:output) }
                try directory(output.deletingLastPathComponent())
                try fm.copyItem(at:original,to:output)
            }
            next = merged
        }
        guard renamex_np(next.path, personal.path, UInt32(RENAME_SWAP)) == 0 else { throw Failure("Could not activate the restored profile") }
        try? fm.removeItem(at:incoming)
        try? fm.removeItem(at:file("scripted-characters.json"))
    }
}
