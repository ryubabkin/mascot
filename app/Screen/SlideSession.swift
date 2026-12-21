import Foundation

struct SlideSession {
    let count: Int
    var index = 0
    var covered = Set<Int>()
    var remaining: TimeInterval
    var playingSince: Date?
    var paused: Bool { playingSince == nil }
    func seconds(_ now: Date) -> Int {
        max(0, Int(ceil(remaining - max(0, now.timeIntervalSince(playingSince ?? now)))))
    }
    mutating func pause(_ now: Date) {
        remaining = Double(seconds(now)); playingSince = nil
    }
    mutating func show(_ page: Int, now: Date) {
        pause(now)
        guard (0..<count).contains(page) else { return }
        index = page
    }
    mutating func resume(_ now: Date) {
        if paused && remaining > 0 { playingSince = now; covered.insert(index) }
    }
    func status(_ now: Date) -> String {
        "page \(index+1) of \(count), \(covered.count) covered, \(seconds(now)) seconds left, \(paused ? "paused" : "running")"
    }
}
