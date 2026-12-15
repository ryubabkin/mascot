// How this user usually works: how many requests come within ten
// minutes, how long the gaps between them are, at which hours they come, and how often each thing happens around it.
// Counts only, never what was asked; kept in rhythm.json, readable only by the user, and Settings can forget it.
// Each day weighs 0.97 of the day after it (a half-life of about three weeks), so a change in how the user works is
// followed within a month. A prior of ten observations, shaped like the fixed numbers used before (six requests in two
// minutes, two quiet hours), carries it until it has its own; below 30 observations no usual range is given. The
// conversation is told the numbers and the usual range, never a verdict: what is unusual, and what it means, is its own
// to judge.
import Foundation

struct Rhythm: Codable, Equatable {
    static let keep = 0.97, prior = 10.0, enough = 30
    // Requests in the ten minutes up to one, counted at each: 1, 2, 3, 4-5, 6-8, 9-12, 13-20, more.
    static let burstFrom = [1, 2, 3, 4, 6, 9, 13, 21]
    static let burstPrior = [4, 2.5, 1.5, 1, 0.5, 0.3, 0.15, 0.05]
    // The gap before a request: ten bins, even on a log scale from 10 s to 8 h (shorter ones in the first, longer in the last).
    static let gapEdges: [Double] = (0...10).map { 10 * pow(2880, Double($0) / 10) }
    static let gapPrior = [0.6, 0.9, 1.1, 1.3, 1.4, 1.4, 1.2, 1.0, 0.7, 0.4]

    var day: Date?                                          // the start of the day still being counted
    var burst = Array(repeating: 0.0, count: 8), gap = Array(repeating: 0.0, count: 10)
    var burstsSeen = 0, gapsSeen = 0                        // as they came, for "enough"
    var hours = Array(repeating: 0.0, count: 24)            // days with a request in each hour, weighted
    var days = 0.0, daysSeen = 0                            // days it was used, weighted and as they came
    var today: [Int] = [], usedToday = false                // the hours with a request today; anything happened today
    var kinds: [String: Double] = [:]                       // how often each thing around it happened on the days before, weighted
    var kindsToday: [String: Double] = [:]                  // and today so far
    var recent: [Date] = []                                 // the requests of the last ten minutes
    var last: Date?, lastGap: Double?                       // the latest request, and the gap before it
    private enum CodingKeys: String, CodingKey { case day, burst, gap, burstsSeen, gapsSeen, hours, days, daysSeen, today, usedToday, kinds, kindsToday, last, lastGap }      // not `recent`

    // A new day: the one before is counted, and everything weighs a little less for each day gone by.
    mutating func roll(_ now: Date) {
        let start = Calendar.current.startOfDay(for: now)
        guard let day else { self.day = start; return }
        guard start > day else { return }
        if usedToday {
            days += 1; daysSeen += 1
            for h in today { hours[h] += 1 }
            for (k, n) in kindsToday { kinds[k, default: 0] += n }
        }
        let gone = max(1, Calendar.current.dateComponents([.day], from: day, to: start).day ?? 1)
        let w = pow(Self.keep, Double(gone))
        burst = burst.map { $0 * w }; gap = gap.map { $0 * w }; hours = hours.map { $0 * w }
        days *= w; kinds = kinds.mapValues { $0 * w }
        today = []; kindsToday = [:]; usedToday = false; self.day = start
    }

    mutating func request(at now: Date) {
        roll(now)
        recent = recent.filter { now.timeIntervalSince($0) < 600 } + [now]
        burst[Self.burstBin(recent.count)] += 1; burstsSeen += 1
        if let last {
            let g = max(0, now.timeIntervalSince(last))
            gap[Self.gapBin(g)] += 1; gapsSeen += 1; lastGap = g
        }
        last = now; usedToday = true
        let h = Calendar.current.component(.hour, from: now)
        if !today.contains(h) { today.append(h) }
    }
    mutating func happened(_ kind: String, at now: Date) {
        roll(now)
        kindsToday[kind, default: 0] += 1; usedToday = true
    }

    // A file of another shape (a later version's bins, a hand edit) is not used.
    var fits: Bool { burst.count == 8 && gap.count == 10 && hours.count == 24 && today.allSatisfy { (0..<24).contains($0) } }
    // How much is known now: old observations weigh less, so "enough" fades with them.
    var burstWeight: Double { burst.reduce(0, +) }
    var gapWeight: Double { gap.reduce(0, +) }

    static func burstBin(_ n: Int) -> Int { burstFrom.lastIndex { n >= $0 } ?? 0 }
    static func gapBin(_ g: Double) -> Int { min(9, max(0, (gapEdges.lastIndex { g >= $0 } ?? 0))) }

    // The 10th and 90th percentiles, as bins, of what was seen with the prior.
    static func usual(_ counts: [Double], _ prior: [Double]) -> (low: Int, high: Int) {
        let all = zip(counts, prior).map { $0 + $1 }, total = all.reduce(0, +)
        var sum = 0.0, low = 0, high = all.count - 1, lowFound = false
        for (i, c) in all.enumerated() {
            sum += c
            if !lowFound && sum >= 0.1 * total - 1e-9 { low = i; lowFound = true }      // 1e-9: sums of tenths are not exact
            if sum >= 0.9 * total - 1e-9 { high = i; break }
        }
        return (low, high)
    }
    static func span(_ seconds: Double, uk: Bool = false) -> String {
        let (s, m, h) = uk ? ("с", "хв", "год") : ("s", "min", "h")
        return seconds < 90 ? "\(Int(seconds.rounded())) \(s)" : seconds < 5400 ? "\(Int((seconds / 60).rounded())) \(m)"
            : seconds < 36000 ? String(format: "%.1f ", seconds / 3600) + h : "\(Int((seconds / 3600).rounded())) \(h)"
    }
    var usualBurst: String? { burstRange() }
    var usualGap: String? { gapRange() }
    func burstRange(uk: Bool = false) -> String? {
        guard burstWeight >= Double(Self.enough) else { return nil }
        let u = Self.usual(burst, Self.burstPrior), top = u.high + 1 < Self.burstFrom.count ? "\(Self.burstFrom[u.high + 1] - 1)" : uk ? "понад 20" : "more than 20"
        return "\(Self.burstFrom[u.low]) \(uk ? "до" : "to") \(top)"
    }
    func gapRange(uk: Bool = false) -> String? {
        guard gapWeight >= Double(Self.enough) else { return nil }
        let u = Self.usual(gap, Self.gapPrior)
        let low = u.low == 0 ? (uk ? "менше " : "under ") + Self.span(Self.gapEdges[1], uk: uk) : Self.span(Self.gapEdges[u.low], uk: uk)
        let high = u.high == 9 ? (uk ? "понад " : "over ") + Self.span(Self.gapEdges[9], uk: uk) : Self.span(Self.gapEdges[u.high + 1], uk: uk)
        return "\(low) \(uk ? "до" : "to") \(high)"
    }
    // The share of days it was used on which a request came in this hour; quiet hours begin low, the others even.
    func hourShare(_ hour: Int, quiet: (from: Int, to: Int)) -> Double {
        let (from, to) = quiet, inQuiet = from != to && (from < to ? hour >= from && hour < to : hour >= from || hour < to)
        let start = inQuiet ? 0.1 : 0.5
        let open = usedToday && today.contains(hour) ? 1.0 : 0
        return (hours[hour] + open + Self.prior * start) / (days + (usedToday ? 1 : 0) + Self.prior)
    }

    // What a request's status tells the conversation, counting that request (recorded just before): numbers and the
    // usual range, nothing judged. Short plain facts, as the helper
    // takes a status (letters, numbers, commas and full stops; 120 characters each).
    func facts(now: Date, quiet: (from: Int, to: Int)) -> [String: String] {
        var f: [String: String] = [:]
        let n = recent.filter { now.timeIntervalSince($0) < 600 }.count
        f["requests"] = "\(n) in the last 10 min with this one, " + (usualBurst.map { "usual for you \($0)" } ?? "no usual range yet, \(Int(burstWeight.rounded())) recent seen")
        if let lastGap {
            f["this request"] = "\(Self.span(lastGap)) after the one before, " + (usualGap.map { "usual gap \($0)" } ?? "no usual gap yet, \(Int(gapWeight.rounded())) recent seen")
        }
        let hour = Calendar.current.component(.hour, from: now), used = daysSeen + (usedToday ? 1 : 0)
        let share = Int((hourShare(hour, quiet: quiet) * 100).rounded())
        f["this hour"] = String(format: "%02d to %02d, you made requests in it on about %d percent of days, %d day%@ seen", hour, (hour + 1) % 24, share, used, used == 1 ? "" : "s")
        return f
    }
    // How often things of these kinds come, a day, over the days it was used.
    // Over the whole days before today, and today so far.
    func often(_ names: [String]) -> String {
        guard !names.isEmpty else { return "" }
        let each = names.map { k -> String in
            let today = Int(kindsToday[k] ?? 0)
            guard days > 0 else { return "\(k) \(today) today so far" }
            let a = (kinds[k] ?? 0) / days
            return "\(k) about \(a >= 10 ? "\(Int(a.rounded()))" : String(format: "%.1f", a)) a day, \(today) today so far"
        }
        return each.joined(separator: "; ") + (daysSeen > 0 ? " (over the \(daysSeen) day\(daysSeen == 1 ? "" : "s") before)" : " (no day before today seen)")
    }
    // For Settings: the usual, in one line.
    func summary(uk: Bool) -> String {
        let seen = daysSeen + (usedToday ? 1 : 0)
        return (uk ? [burstRange(uk: true).map { "\($0) запитів за 10 хв" }, gapRange(uk: true).map { "проміжки \($0)" }, "\(burstsSeen) запитів за \(seen) дн."]
                   : [usualBurst.map { "\($0) requests in 10 min" }, usualGap.map { "gaps of \($0)" }, "\(burstsSeen) requests over \(seen) day\(seen == 1 ? "" : "s")"]).compactMap { $0 }.joined(separator: "; ")
    }
    var empty: Bool { burstsSeen == 0 && kinds.isEmpty && kindsToday.isEmpty }
}
