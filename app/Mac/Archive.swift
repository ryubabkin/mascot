import Foundation
import PDFKit
import Vision
import CryptoKit

struct ArchiveError: LocalizedError {
    let errorDescription: String?
    init(_ reason: String) { errorDescription = reason }
}

struct ArchiveGrant: Codable, Equatable, Identifiable {
    let path: String, identity: String
    let content: Bool, session: Bool
    var id: String { path }

    static func stamp(_ s: stat) -> String {
        "\(s.st_dev):\(s.st_ino):\(s.st_birthtimespec.tv_sec):\(s.st_birthtimespec.tv_nsec)"
    }
    init?(folder: String, content: Bool, session: Bool) {
        let path = folder
        var info = stat()
        guard path != "/", path != NSHomeDirectory(), realpathMatches(path),
              lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFDIR,
              access(path, R_OK | X_OK) == 0 else { return nil }
        self.path = path
        identity = Self.stamp(info)
        self.content = content
        self.session = session
    }
    var available: Bool { Self(folder: path, content: content, session: session) == self }
}

func realpathMatches(_ path: String) -> Bool {
    guard !path.utf8.contains(0), let bytes = realpath(path, nil) else { return false }
    defer { free(bytes) }
    return String(cString: bytes).utf8.elementsEqual(path.utf8)
}

struct ArchiveScope {
    let cancellation: Progress
    let roots: [ArchiveGrant]
    let excluded: [String]
    init(_ grants: [ArchiveGrant], denied: [String], cancellation: Progress = Progress(totalUnitCount: 1)) {
        self.cancellation = cancellation
        roots = grants
        excluded = denied.flatMap { raw -> [String] in
            let url = URL(fileURLWithPath: (raw as NSString).expandingTildeInPath)
            return [url.path, url.standardizedFileURL.path, url.resolvingSymlinksInPath().path].map { $0.lowercased() }
        }
    }

    func permits(_ path: String, root: ArchiveGrant) -> Bool {
        guard !cancellation.isCancelled, path == root.path || path.hasPrefix(root.path + "/"),
              !path.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !path.split(separator: "/").contains(where: { $0.hasPrefix(".") || $0.lowercased().hasSuffix(".app") })
        else { return false }
        let lower = path.lowercased()
        return !excluded.contains { $0 == "/" || lower == $0 || lower.hasPrefix($0 + "/") }
    }

    func file(_ path: String, content: Bool) throws -> (ArchiveGrant, stat) {
        var info = stat()
        let url = URL(fileURLWithPath: path)
        guard let root = roots.filter({ permits(path, root: $0) }).max(by: { $0.path.count < $1.path.count }),
              (!content || root.content), root.available, realpathMatches(path),
              lstat(path, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
              info.st_flags & UInt32(SF_DATALESS) == 0,
              let values = try? url.resourceValues(forKeys: [.isAliasFileKey, .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]),
              values.isAliasFile == false, values.isUbiquitousItem != true || values.ubiquitousItemDownloadingStatus == .current
        else { throw ArchiveError("Unavailable, excluded, linked, offline or outside archive permission. Check Settings → Privacy → Archive.") }
        return (root, info)
    }

    static func same(_ a: stat, _ b: stat) -> Bool {
        ArchiveGrant.stamp(a) == ArchiveGrant.stamp(b) && a.st_size == b.st_size &&
        a.st_mtimespec.tv_sec == b.st_mtimespec.tv_sec && a.st_mtimespec.tv_nsec == b.st_mtimespec.tv_nsec
    }

    func bytes(_ path: String) throws -> Data {
        let (_, before) = try file(path, content: true)
        guard before.st_size <= 24 * 1024 * 1024 else { throw ArchiveError("File exceeds the 24 MiB local limit.") }
        let fd = open(path, O_RDONLY | O_NOFOLLOW_ANY | O_NONBLOCK)
        guard fd >= 0 else { throw ArchiveError("macOS denied access.") }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var actual = stat()
        guard fstat(fd, &actual) == 0, Self.same(before, actual),
              let data = try? handle.read(upToCount: Int(before.st_size) + 1) ?? Data(), data.count == before.st_size,
              Self.same(before, try file(path, content: true).1)
        else { throw ArchiveError("File changed or unreadable.") }
        return data
    }

    // Stop reading at a fixed budget even on a busy volume. Only names survive the pipeline.
    static func indexed(_ dir: String, _ query: String, _ names: Bool) throws -> [String] {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        process.arguments = ["-0", "-onlyin", dir] + (names ? ["-name"] : []) + [query]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        DispatchQueue.global().asyncAfter(deadline: .now() + 6) { if process.isRunning { process.terminate() } }
        defer { if process.isRunning { process.terminate() } }
        var data = Data()
        let stream = pipe.fileHandleForReading
        while data.count < 256 * 1024, let chunk = try stream.read(upToCount: 16384), !chunk.isEmpty {
            data.append(chunk)
        }
        if data.isEmpty {
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw ArchiveError("Spotlight unavailable.") }
        }
        return data.split(separator: 0, omittingEmptySubsequences: false).dropLast().compactMap { String(data: $0, encoding: .utf8) }
    }

    func search(_ query: String, folder: String?, names: Bool, scan: Bool, limit: Int,
                index: (String, String, Bool) throws -> [String] = Self.indexed) throws -> String {
        guard !query.isEmpty, !query.hasPrefix("-"), !query.utf8.contains(0), !scan || folder != nil else {
            throw ArchiveError("Supply search terms and select a folder for a direct filename scan.")
        }
        let words = query.lowercased().split(separator: " ").map(String.init)
        var hits = [String: (Int, Int)](), searched = 0, skipped = 0
        for root in roots {
            guard !cancellation.isCancelled else { throw ArchiveError("Permission changed.") }
            let dir = folder ?? root.path
            guard permits(dir, root: root) else { continue }
            guard root.available, realpathMatches(dir), access(dir, R_OK | X_OK) == 0 else { skipped += 1; continue }
            let candidates: [String]
            if scan {
                guard let entries = FileManager.default.enumerator(at: URL(fileURLWithPath: dir), includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants]) else { skipped += 1; continue }
                candidates = entries.prefix(300).compactMap { ($0 as? URL)?.path }
            } else {
                guard let found = try? index(dir, query, names || !root.content) else { skipped += 1; continue }
                candidates = found
            }
            searched += 1
            for path in candidates.prefix(300) where path.hasPrefix(dir + "/") {
                let name = (path as NSString).lastPathComponent.lowercased()
                let score = words.filter { name.contains($0) }.count
                guard !scan || score > 0, let (owner, info) = try? file(path, content: false),
                      owner == root else { continue }
                hits[path] = (score + (name == query.lowercased() ? 10 : 0), info.st_mtimespec.tv_sec)
            }
        }
        guard !cancellation.isCancelled else { throw ArchiveError("Permission changed.") }
        guard searched > 0 else { throw ArchiveError("No accessible approved archive folder. Check permissions, volume and index in Settings → Privacy → Archive.") }
        let paths = hits.keys.sorted { hits[$0]! > hits[$1]! }.prefix(max(1, min(5, limit)))
        let sources = paths.filter { (try? file($0, content: false)) != nil }
        let note = scan ? "Direct filename scan, first 300 entries only." : "Spotlight sample. Index coverage may be incomplete. Use scan in a selected folder for unindexed names."
        return ([note + (skipped > 0 ? " Some scopes unavailable." : "")] + (sources.isEmpty ? ["No matches in sample."] : sources)).joined(separator: "\n")
    }

    static func recognize(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    static func extract(_ data: Data, path: String, page: Int) throws -> String {
        switch (path as NSString).pathExtension.lowercased() {
        case "pdf":
            guard page > 0, let doc = PDFDocument(data: data), let sheet = doc.page(at: page - 1) else { throw ArchiveError("Page unavailable.") }
            if let text = sheet.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return text }
            let image = sheet.thumbnail(of: CGSize(width: 1500, height: 1900), for: .mediaBox)
            if let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) { return try recognize(cg) }
        case "png", "jpg", "jpeg", "heic":
            if let source = CGImageSourceCreateWithData(data as CFData, nil),
               let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true,
                   kCGImageSourceThumbnailMaxPixelSize: 2000, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) {
                return try recognize(image)
            }
        default:
            if let text = String(data: data, encoding: .utf8), !text.utf8.contains(0) { return text }
        }
        throw ArchiveError("Use UTF-8 text, a PDF page or an image.")
    }

    func passage(_ path: String, query: String, page: Int) throws -> String {
        let text = try Self.extract(bytes(path), path: path, page: page)
        guard !cancellation.isCancelled else { throw ArchiveError("Permission changed.") }
        let start = query.isEmpty ? text.startIndex : text.localizedStandardRange(of: query)?.lowerBound
        guard let start else { throw ArchiveError("No matching passage on this page.") }
        let heading = text[..<start].split(separator: "\n").last { $0.hasPrefix("#") }?.prefix(100) ?? ""
        let line = text[..<start].utf8.filter { $0 == 10 }.count + 1
        return "\(path) · page \(page), line \(line) \(heading)\n\(text[..<start].suffix(180))\(text[start...].prefix(900))"
    }
}
