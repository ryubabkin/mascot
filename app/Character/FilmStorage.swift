import Foundation
import Compression

extension Film {
    var memoryCost: Int {
        frames.reduce(0) { total, frame in
            total + frame.count * MemoryLayout<Shape>.stride + frame.reduce(0) { $0 + $1.points.count * MemoryLayout<CGPoint>.stride }
        }
    }
}

extension FilmCache {
    static let fetch = DispatchQueue(label:"Buddy.films.read", qos:.userInitiated)
    static let io = DispatchQueue(label:"Buddy.films", qos:.utility)
    static let budget = 100 * 1024 * 1024
    static let largest = 8_000_000
    // Accessed only on io. Eviction leaves 10% free. Recount once the next
    // writes could fill it instead of enumerating every file for every render.
    nonisolated(unsafe) private static var available: [URL:Int] = [:]
    // Preserve the original helper packet. Re-encoding thousands of tiny JSON
    // arrays on the main actor used to cost more than validating the film.
    func persist(_ packet: Data, forKey key: String) {
        guard let folder, let url = file(key, in:folder)?.deletingPathExtension().appendingPathExtension("film"),
              packet.count < Self.largest else { return }
        Self.io.async {
            do {
                let packed = try (packet as NSData).compressed(using:.lzfse) as Data
                try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                try packed.write(to:url, options:.atomic)
                let cost = (try? url.resourceValues(forKeys:[.fileAllocatedSizeKey]).fileAllocatedSize) ?? packed.count
                Self.available[folder, default:0] -= cost
                if (Self.available[folder] ?? 0) <= 0 {
                    Self.available[folder] = try Self.trim(folder)
                }
                let legacy = url.deletingPathExtension().appendingPathExtension("json")
                if FileManager.default.fileExists(atPath:legacy.path) { try? FileManager.default.removeItem(at:legacy) }
            } catch { /* The cache is disposable. Keep playing the validated film. */ }
        }
    }
    func cached(_ key: String) -> (Film,String)? {
        guard let url = file(key,in:folder)?.deletingPathExtension().appendingPathExtension("film"),
              let size = try? url.resourceValues(forKeys:[.fileSizeKey]).fileSize, size < Self.largest,
              let bytes = try? Data(contentsOf:url), !bytes.isEmpty else { return nil }
        // Bound decompression even when a cache file has been replaced or damaged.
        var decoded = Data(count:Self.largest)
        let n = decoded.withUnsafeMutableBytes { out in bytes.withUnsafeBytes { input in
            compression_decode_buffer(out.bindMemory(to:UInt8.self).baseAddress!, Self.largest,
                                      input.bindMemory(to:UInt8.self).baseAddress!, bytes.count,nil,COMPRESSION_LZFSE)
        }}
        guard n > 0, n < Self.largest else { return nil }
        decoded.count = n
        guard let message = try? JSONSerialization.jsonObject(with: decoded) as? [String:Any],
              let source = message["source"] as? String, source.count == 64,
              let film = Film(message["film"]) else { return nil }
        try? FileManager.default.setAttributes([.modificationDate: Date()],ofItemAtPath:url.path)
        return (film,source)
    }
    @discardableResult static func trim(_ dir: URL, limit: Int = budget) throws -> Int {
        let fm = FileManager.default
        let keys: Set<URLResourceKey> = [.fileAllocatedSizeKey,.contentModificationDateKey,.isRegularFileKey]
        var total = 0, files: [(URL,Date,Int)] = []
        for file in try fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:Array(keys)) where file.pathExtension == "film" || file.pathExtension == "json" {
            guard let attrs = try? file.resourceValues(forKeys:keys), attrs.isRegularFile == true else { continue }
            let bytes = attrs.fileAllocatedSize ?? 0
            total += bytes; files.append((file,attrs.contentModificationDate ?? .distantPast,bytes))
        }
        guard total > limit || limit == 0 else { return limit - total }
        for (file,_,bytes) in files.sorted(by: { $0.1 < $1.1 }) {
            if limit > 0 && total <= limit * 9 / 10 { break }
            try fm.removeItem(at:file); total -= bytes
        }
        return limit - total
    }
}
