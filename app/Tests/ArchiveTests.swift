import AppKit

extension SelfTests {
    static func archive(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-archive" else { return }
        var failed = false
        func check(_ name: String, _ pass: Bool) {
            print(pass ? "ok" : "FAIL", name)
            if !pass { failed = true }
        }
        let fm = FileManager.default, id = UUID().uuidString
        let base = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(id)
        let suite = UserDefaults(suiteName: id)!
        do {
            try fm.createDirectory(at: base, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: base); suite.removePersistentDomain(forName: id) }
            let root = base.path + "/Work", closed = root + "/Closed", target = root + "/Proposal.md"
            try fm.createDirectory(atPath: closed, withIntermediateDirectories: true)
            for path in [target, closed + "/private.md", root + "/.env", base.path + "/outside.md"] {
                try "# Memory\nLocal speech".write(toFile: path, atomically: true, encoding: .utf8)
            }
            try fm.createSymbolicLink(atPath: root + "/escape", withDestinationPath: base.path + "/outside.md")
            let grant = ArchiveGrant(folder: root, content: true, session: false)!
            let access = ArchiveAccess(suite)
            access.replace(root, with: grant)
            access.replace(closed, with: ArchiveGrant(folder: closed, content: false, session: true))
            check("only permanent approval survives restart", ArchiveAccess(suite).roots == [grant])
            let scope = ArchiveScope(access.roots, denied: [closed])
            let result = try scope.search("speech", folder: nil, names: false, scan: false, limit: 50) { _, _, _ in
                [target, closed + "/private.md", root + "/escape", root + "/.env", base.path + "/outside.md"]
            }
            check("deny beats nested grant, link and sibling excluded", result.split(separator: "\n").dropFirst().map(String.init) == [target])
            let direct = try scope.search("proposal", folder: root, names: true, scan: true, limit: 5)
            check("unindexed direct fallback", direct.contains(target))
            let passage = try scope.passage(target, query: "speech", page: 1)
            check("passage cites file, line and heading", passage.contains(target) && passage.contains("line 2 # Memory"))
            let names = ArchiveScope([ArchiveGrant(folder: root, content: false, session: true)!], denied: [])
            check("names never imply read", (try? names.bytes(target)) == nil)
            let twin = root + "/Copy.md", dest = root + "/Final.md"
            try fm.copyItem(atPath: target, toPath: twin)
            let duplicate = try scope.compare(target, twin, page: 1)
            check("same bytes across different names", duplicate.contains("Identical content"))
            let plan = try ArchiveMove(twin, to: dest, reason: "Organise", scope: scope)
            check("no mutation during preview", !fm.fileExists(atPath: dest))
            try "Changed".write(toFile: twin, atomically: true, encoding: .utf8)
            check("source replaced since preview", (try? plan.apply(scope)) == nil)
            let difference = try scope.compare(target, twin, page: 1)
            check("differences are cited without guessing lineage", difference.contains("line 1") && difference.contains("unverified"))
            check("no overwrite", (try? ArchiveMove(twin, to: target, reason: "Collision", scope: scope)) == nil)
            check("outside tree", (try? ArchiveMove(twin, to: base.path + "/X.md", reason: "Escape", scope: scope)) == nil)
            let move = try ArchiveMove(twin, to: dest, reason: "Organise", scope: scope)
            let undo = try move.apply(scope)
            check("first drop, second untouched", fm.fileExists(atPath: dest) && fm.fileExists(atPath: target))
            try "Occupied".write(toFile: twin, atomically: true, encoding: .utf8)
            check("undo refuses a conflict", (try? undo.apply(scope)) == nil)
            try fm.removeItem(atPath: twin)
            let redo = try undo.apply(scope)
            check("safe undo", fm.fileExists(atPath: twin) && !fm.fileExists(atPath: dest))
            let reverse = try redo.apply(scope)
            try "Edited".write(toFile: dest, atomically: false, encoding: .utf8)
            check("undo preserves edits", (try? reverse.apply(scope)) == nil)
            let pdf = root + "/Draft.pdf"
            let picture = NSTextView(frame: NSRect(x: 0, y: 0, width: 280, height: 100))
            picture.string = "Archive citation"
            try picture.dataWithPDF(inside: picture.bounds).write(to: URL(fileURLWithPath: pdf))
            let cited = try scope.passage(pdf, query: "citation", page: 1)
            check("unindexed PDF is cited", cited.contains(pdf) && cited.contains("page 1"))
            let ticket = access.revision
            let running = ArchiveScope(access.roots, denied: [], cancellation: access.cancellation)
            let late = try? running.search("secret", folder: root, names: true, scan: false, limit: 5) { _, _, _ in
                access.replace(root)
                return [target]
            }
            check("mid-search revoke cancels subsequent reads and output", late == nil && (try? running.bytes(target)) == nil)
            check("revoke invalidates pending request and storage", ticket != access.revision && ArchiveAccess(suite).roots.isEmpty)
            try fm.moveItem(atPath: root, toPath: root + "-moved")
            check("disconnected folder", !grant.available)
            try fm.createDirectory(atPath: root, withIntermediateDirectories: true)
            check("replacement cannot inherit approval", !grant.available)
        } catch { print(error); failed = true }
        exit(failed ? 1 : 0)
    }
}
