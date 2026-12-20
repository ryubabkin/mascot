import Foundation

// Reduce samples in memory. Neither screen positions nor individual frames leave this accumulator.
struct ContactCheck {
    private var samples = 0, changes = 0, misses = 0
    private var worst = 0.0
    mutating func sample(_ actual: CGPoint, _ expected: CGPoint, changed: Bool = false, aligned: Bool? = nil) {
        samples += 1
        if changed { changes += 1 }
        let gap = hypot(actual.x - expected.x, actual.y - expected.y)
        if !(aligned ?? (gap <= 1)) || !gap.isFinite { misses += 1 }
        if gap.isFinite { worst = max(worst, gap) }
    }
    enum Action: String { case pencil, erase, sticker, writing, point }
    func report(_ action: Action) -> [String: Any]? {
        guard samples > 0 else { return nil }
        return ["event": "contact", "kind": action.rawValue, "samples": samples,
                "misses": misses, "gap_pt": worst, "pose_changes": changes]
    }
    static func run(dx: CGFloat, facing: Int) -> [String: Any]? {
        guard abs(dx) > 1 else { return nil }
        return ["event": "travel", "kind": dx < 0 ? "left" : "right",
                "ok": facing == (dx < 0 ? -1 : 1)]
    }
}

// Only the selected route and helper reply are compared. Never retain a voice ID in a log.
struct VoiceCheck {
    let uk: Bool, engine: String, voice: String, start: Double
    func playback(engine actual: String?, voice id: String?, at end: Double) -> [String: Any] {
        let known = ["apple", "holos", "supertonic", "kokoro"]
        let label = actual.flatMap { known.contains($0) ? $0 : nil } ?? "unknown"
        let systemUK = uk && engine == "apple" && voice == "apple"
        let match = engine == actual && (systemUK ? id == "uk-UA" : id == voice)
        return ["event": "voice route", "kind": uk ? "uk" : "en",
                "engine": label,
                "outcome": actual == nil || id == nil ? "unverified" : match ? "match" : "mismatch",
                "ms": Int(max(0, end - start) * 1000)]
    }
}

@MainActor extension Model {
    enum PartStage: String { case planned, opening, started, skipped, interrupted, spoken, acknowledged, expired }
    func tracePart(_ part: MorningPart, _ stage: PartStage) {
        guard part.slot > 0 else { return }
        record(["event": "briefing topic", "slot": part.slot, "total": part.slots, "outcome": stage.rawValue])
    }

    // Edge changes only. A lock and display sleep can describe the same interval.
    func traceAvailability() {
        let state = (desktopUnavailable ? 1 : 0) | (inCallNow ? 2 : 0) | ((presenting || sharedHolds) ? 4 : 0)
        guard diagnosticHolds != state else { return }
        diagnosticHolds = state
        record(["event": "attention boundary", "holds": state, "pending": pendingNews?.numbers.count ?? 0])
    }
}
