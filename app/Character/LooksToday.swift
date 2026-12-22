import Foundation

// What today's looks were woken by, what they cost, and how many had words: a fact for the next look, which decides by
// it what to skip and when to look again. Counts and kinds only.
struct LooksToday: Codable, Equatable {
    var day = "", looks = 0, tokens = 0, words = 0
    var kinds: [String: Int] = [:], spoke: [String: Int] = [:]
    mutating func add(kinds woke: [String], tokens spent: Int, words had: Bool, now: Date) {
        let today = BoardMemory.dayKey(now)
        if day != today { self = LooksToday(day: today) }
        looks += 1; tokens += max(0, spent); if had { words += 1 }
        for k in Set(woke) { kinds[k, default: 0] += 1; if had { spoke[k, default: 0] += 1 } }
    }
    func text(now: Date) -> String? {
        guard day == BoardMemory.dayKey(now), looks > 0 else { return nil }
        let most = kinds.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(5)
        return "\(looks), \(tokens / 1000)K tokens, \(words) with words; woken by "
            + most.map { "\($0.key) \($0.value) (words \(spoke[$0.key] ?? 0))" }.joined(separator: ", ")
    }
}
