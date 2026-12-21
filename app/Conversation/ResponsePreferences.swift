import Foundation
import Combine

// Only direct user edits go here. Reactions stay in the short-lived AttentionHistory.
struct ResponsePreference: Codable, Identifiable, Equatable {
    let id: UUID
    let text: String
    let expires: Date?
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

    func context(now: Date) -> [String] {
        let eligible = entries.reversed().filter { ($0.expires ?? .distantFuture) > now }
        return eligible.sorted { $0.expires != nil && $1.expires == nil }.map { $0.text }
    }
}
