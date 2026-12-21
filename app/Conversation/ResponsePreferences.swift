import Foundation
import Combine

// Only direct user edits go here. Reactions stay in the short-lived AttentionHistory.
struct ResponsePreference: Codable, Identifiable, Equatable {
    let id: UUID
    let text: String
    let folder: ArchiveGrant?
    let expires: Date?

    func applies(files: [String], now: Date) -> Bool {
        if let expires, expires <= now { return false }
        guard let folder else { return true }
        return !files.isEmpty && folder.available && files.allSatisfy {
            $0.hasPrefix(folder.path + "/") && realpathMatches($0)
        }
    }
}

final class ResponsePreferences: ObservableObject {
    static let shared = ResponsePreferences()
    private let defaults: UserDefaults
    @Published private(set) var entries: [ResponsePreference]
    init(_ defaults: UserDefaults = .standard) {
        self.defaults = defaults
        entries = (try? JSONDecoder().decode([ResponsePreference].self,
            from: defaults.data(forKey: "responsePreferences") ?? Data()))?.filter { $0.expires == nil } ?? []
    }

    func save(_ item: ResponsePreference?, replacing id: UUID? = nil, now: Date = Date()) {
        entries.removeAll { $0.id == id || ($0.expires ?? .distantFuture) <= now }
        if let item, entries.count < 8, item.text.count <= 160, !item.text.isEmpty { entries.append(item) }
        defaults.set(try? JSONEncoder().encode(entries.filter { $0.expires == nil }), forKey: "responsePreferences")
    }

    func context(_ files: [String], now: Date) -> [String] {
        let eligible = entries.filter { $0.applies(files: files, now: now) }
        return eligible.sorted { rank($0) > rank($1) }.map { $0.text }
    }

    private func rank(_ item: ResponsePreference) -> Int {
        (item.expires == nil ? 0 : 10000) + (item.folder?.path.count ?? 0)
    }
}
