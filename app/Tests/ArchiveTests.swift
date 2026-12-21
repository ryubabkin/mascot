import AppKit

extension SelfTests {
    static func archive(_ args: [String]) {
        guard args.contains("--selftest-archive") else { return }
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
            let ticket = access.revision
            access.replace(root)
            check("revoke invalidates pending request and storage", ticket != access.revision && ArchiveAccess(suite).roots.isEmpty)
            try fm.moveItem(atPath: root, toPath: root + "-moved")
            check("disconnected folder", !grant.available)
            try fm.createDirectory(atPath: root, withIntermediateDirectories: true)
            check("replacement cannot inherit approval", !grant.available)
        } catch { print(error); failed = true }
        exit(failed ? 1 : 0)
    }
}
