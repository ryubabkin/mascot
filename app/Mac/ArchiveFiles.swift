import Foundation
import CryptoKit

extension ArchiveScope {
    func compare(_ first: String, _ second: String, page: Int) throws -> String {
        let a = try bytes(first), b = try bytes(second)
        let meta = "\(first) (\(a.count) bytes)\n\(second) (\(b.count) bytes)"
        if SHA256.hash(data: a) == SHA256.hash(data: b) { return meta + "\nIdentical content (SHA-256)." }
        guard let left = try? Self.extract(a, path: first, page: page),
              let right = try? Self.extract(b, path: second, page: page) else {
            return meta + "\nDifferent bytes. Text comparison unavailable."
        }
        let x = left.split(separator: "\n", omittingEmptySubsequences: false)
        let y = right.split(separator: "\n", omittingEmptySubsequences: false)
        let same = zip(x,y).prefix { $0 == $1 }.count
        let header = meta + "\nDifferent files. Version relationship unverified. Page \(page)."
        guard same < max(x.count, y.count) else { return header + " Extracted text matches." }
        func snippet(_ lines: [Substring]) -> String {
            String(lines.dropFirst(same).prefix(3).map { $0.prefix(180) }.joined(separator: "\n"))
        }
        return header + " First difference at line \(same+1).\nFirst: \(snippet(x))\nSecond: \(snippet(y))"
    }
}

// One immutable preview per click. Undo uses the same checks with the locations reversed.
struct ArchiveMove {
    let source: String, destination: String, reason: String
    let grant: ArchiveGrant
    let info: stat
    let parent: String, originalParent: String
    let digest: SHA256.Digest

    static func directory(_ path: String) throws -> String {
        let dir = (path as NSString).deletingLastPathComponent
        var info = stat()
        guard realpathMatches(dir), lstat(dir, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              access(dir, W_OK | X_OK) == 0 else { throw ArchiveError("Missing or unwritable parent folder.") }
        return ArchiveGrant.stamp(info)
    }

    init(_ from: String, to: String, reason: String, scope: ArchiveScope) throws {
        let (grant, info) = try scope.file(from, content: true)
        let ext = (from as NSString).pathExtension.lowercased()
        guard !ext.isEmpty, ext == (to as NSString).pathExtension.lowercased(), info.st_mode & 0o111 == 0,
              !to.hasSuffix("/"), scope.permits(to, root: grant),
              !scope.roots.contains(where: { $0 != grant && $0.path.count > grant.path.count && scope.permits(to, root: $0) }),
              !reason.isEmpty, !reason.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw ArchiveError("Choose documents of the same type within one approved tree and supply a reason.") }
        self.grant = grant; self.info = info
        source = from; destination = to; self.reason = reason
        originalParent = try Self.directory(from)
        parent = try Self.directory(to)
        digest = SHA256.hash(data: try scope.bytes(from))
        try validate(scope)
    }

    func validate(_ scope: ArchiveScope) throws {
        let (root, current) = try scope.file(source, content: true)
        var unused = stat()
        guard grant == root, ArchiveScope.same(current, info), current.st_mode == info.st_mode,
              scope.permits(destination, root: root),
              try Self.directory(source) == originalParent, try Self.directory(destination) == parent,
              lstat(destination, &unused) == -1, errno == ENOENT else {
            throw ArchiveError("Already occupied, changed or no longer permitted.")
        }
    }

    func apply(_ scope: ArchiveScope) throws -> ArchiveMove {
        try validate(scope)
        guard SHA256.hash(data: try scope.bytes(source)) == digest else { throw ArchiveError("Contents changed.") }
        let flags = O_DIRECTORY | O_NOFOLLOW_ANY | O_RDONLY
        let a = open((source as NSString).deletingLastPathComponent, flags)
        guard a >= 0 else { throw ArchiveError("Source unavailable.") }
        defer { close(a) }
        let b = open((destination as NSString).deletingLastPathComponent, flags)
        guard b >= 0 else { throw ArchiveError("Destination unavailable.") }
        defer { close(b) }
        let old = (source as NSString).lastPathComponent, new = (destination as NSString).lastPathComponent
        var s = stat(), d = stat(), f = stat()
        guard fstat(a, &s) == 0, fstat(b, &d) == 0, ArchiveGrant.stamp(s) == originalParent,
              ArchiveGrant.stamp(d) == parent, fstatat(a, old, &f, AT_SYMLINK_NOFOLLOW) == 0,
              ArchiveScope.same(f, info), f.st_nlink == 1, f.st_mode == info.st_mode,
              renameatx_np(a, old, b, new, UInt32(RENAME_EXCL)) == 0 else { throw ArchiveError("Move blocked at drop. Check both locations.") }
        return ArchiveMove(reversing: self)
    }

    private init(reversing move: ArchiveMove) {
        source = move.destination; destination = move.source
        grant = move.grant; info = move.info; digest = move.digest
        parent = move.originalParent; originalParent = move.parent
        reason = "Undo previous move"
    }
}
