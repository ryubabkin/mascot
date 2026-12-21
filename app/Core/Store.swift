// The app's small state files (timers, watches, board reminders, announced notices, kept movements).
// Saved atomically and readable only by the user. Read leniently: a field that a newer version added
// and an older file lacks is filled from a template; a file that still can't be read is kept aside as
// "<name>.bad-<time>" instead of being overwritten by the next save, and the problem is logged.
import Foundation

enum Store {
    // Encoded as JSON, then as a plain dictionary: the defaults for fields a file may lack.
    private static func fields<T: Encodable>(_ value: T) -> [String: Any]? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    // Missing keys of an object (or of each object in a list) come from the template.
    static func filled(_ json: Any, with template: [String: Any]?) -> Any {
        guard let template else { return json }
        if let object = json as? [String: Any] { return template.merging(object) { _, saved in saved } }
        if let list = json as? [Any] { return list.map { filled($0, with: template) } }
        return json
    }

    // nil when there is no file, or when it couldn't be read (then it has been kept aside).
    static func load<T: Decodable>(_ type: T.Type, from file: URL, template: [String: Any]? = nil) -> T? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        if let value = try? JSONDecoder().decode(type, from: data) { return value }
        if let json = try? JSONSerialization.jsonObject(with: data), let again = try? JSONSerialization.data(withJSONObject: filled(json, with: template)),
           let value = try? JSONDecoder().decode(type, from: again) { return value }
        setAside(file)
        return nil
    }
    static func load<T: Codable>(_ type: T.Type, from file: URL, template: some Encodable) -> T? { load(type, from: file, template: fields(template)) }

    static func setAside(_ file: URL) {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let aside = file.deletingLastPathComponent().appending(path: "\(file.lastPathComponent).bad-\(stamp)")
        try? FileManager.default.moveItem(at: file, to: aside)
        FileHandle.standardError.write(Data("Store: \(file.lastPathComponent) couldn't be read; kept as \(aside.lastPathComponent)\n".utf8))
    }

    static func save<T: Encodable>(_ value: T, to file: URL) {
        _ = saveChecked(value, to: file)
    }

    static func saveChecked<T: Encodable>(_ value: T, to file: URL) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? data.write(to: file, options: [.atomic])) != nil else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return true
    }
}
