// Debug mode: off unless switched on in Settings. While on, one line per event goes to a small log
// that only the user can read: what kind of thing happened, which tools and outside services were
// used, tokens, cost estimate and times, and what the creature chose and did by itself and why not
// (its looks: scenes, faces, rests, when it looks again, what held it back), and the kind of sound Apple's classifier
// hears in what the Mac plays when it changes (its own label names: "music", "speech"). Never what was said or answered,
// search words, commands, paths or names of the user's things.
import Foundation

struct UsageLog: Sendable {
    var file: URL
    var limit = 5_000_000

    static var standard: UsageLog {
        UsageLog(file: Setup.log("usage.jsonl"))
    }
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "debug") }

    // Only these fields are written, whatever is passed in; text fields are short names.
    private static let words: Set<String> = ["event", "kind", "engine", "model", "tool", "service", "outcome", "scene", "then", "face", "why", "detail", "skip", "group", "read", "next", "by"]
    private static let numbers: Set<String> = ["turn", "compact_ms", "ms", "first_ms", "input", "output", "cached", "cost", "tokens", "turns", "minutes", "ok", "allowed", "auto", "rest", "times", "round", "sure", "waited", "given", "look", "urgent", "chars", "noted", "dropped", "apps", "files", "inlined",
                                                     "total", "prompt", "builtin", "mac", "connectors", "mcp_text", "deferred", "skills", "memory", "messages"]

    static func clean(_ fields: [String: Any]) -> [String: Any] {
        var kept: [String: Any] = [:]
        for (key, value) in fields {
            if words.contains(key), let text = value as? String {
                let plain = text.replacingOccurrences(of: "[^A-Za-z0-9 _.:-]", with: "", options: .regularExpression)
                if !plain.isEmpty { kept[key] = String(plain.prefix(60)) }
            } else if numbers.contains(key), let n = value as? NSNumber, n.doubleValue.isFinite { kept[key] = n }
        }
        return kept
    }

    func add(_ fields: [String: Any], now: Date = Date()) {
        var line = Self.clean(fields)
        guard line["event"] != nil else { return }
        line["time"] = ISO8601DateFormatter().string(from: now)
        guard var data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) else { return }
        data.append(10)
        let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        if size > limit, let old = try? Data(contentsOf: file) {      // full: keep the newer half
            let half = old.suffix(limit / 2)
            let from = half.firstIndex(of: 10).map { half.index(after: $0) } ?? half.startIndex
            try? Data(half[from...]).write(to: file)
        }
        if let handle = try? FileHandle(forWritingTo: file) { _ = try? handle.seekToEnd(); try? handle.write(contentsOf: data); try? handle.close() }
        else {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600])
        }
    }

    // Today's entries, or those of the last `days` days, today included.
    func entries(onTheDayOf now: Date = Date(), days: Int = 1, calendar: Calendar = .current) -> [[String: Any]] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [] }
        let reader = ISO8601DateFormatter()
        let from = calendar.date(byAdding: .day, value: -(max(days, 1) - 1), to: calendar.startOfDay(for: now)) ?? now
        let to = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        return text.split(separator: "\n").compactMap { line in
            guard let entry = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let time = (entry["time"] as? String).flatMap(reader.date(from:)), time >= from, time < to else { return nil }
            return entry
        }
    }

    // Today, or the last `days` days, in a few lines.
    static func summary(_ entries: [[String: Any]], days: Int = 1) -> String {
        let week = days > 1
        if entries.isEmpty { return week ? Language.pick("Nothing logged in the last \(days) days.", "За останні \(days) днів нічого не записано.") : Language.pick("Nothing logged today yet.", "Сьогодні ще нічого не записано.") }
        func of(_ event: String) -> [[String: Any]] { entries.filter { $0["event"] as? String == event } }
        func total(_ key: String, _ list: [[String: Any]]) -> Double { list.reduce(0) { $0 + (($1[key] as? NSNumber)?.doubleValue ?? 0) } }
        func counted(_ list: [[String: Any]], _ key: String) -> String {
            var times: [String: Int] = [:]
            for entry in list { if let name = entry[key] as? String { times[name, default: 0] += 1 } }
            let most: [(String, Int)] = times.map { ($0.key, $0.value) }.sorted { (a: (String, Int), b: (String, Int)) -> Bool in a.1 != b.1 ? a.1 > b.1 : a.0 < b.0 }
            return most.prefix(8).map { (pair: (String, Int)) -> String in "\(pair.0) \(pair.1)" }.joined(separator: ", ")
        }
        func middle(_ key: String, _ list: [[String: Any]]) -> Double? {
            let all = list.compactMap { ($0[key] as? NSNumber)?.doubleValue }.filter { $0 > 0 }.sorted()
            return all.isEmpty ? nil : all[all.count / 2]
        }
        let asked = of("request"), local = of("local"), done = of("done"), tools = of("tool"), approvals = of("approval"), services = of("service"), builds = of("builder")
        var lines = [week ? Language.pick("Last \(days) days: \(asked.count) requests to Claude, \(local.count) handled by the app.", "За \(days) днів: запитів до Claude \(asked.count), виконано самою програмою \(local.count).")
                          : Language.pick("Today: \(asked.count) requests to Claude, \(local.count) handled by the app.", "Сьогодні: запитів до Claude \(asked.count), виконано самою програмою \(local.count).")]
        if !local.isEmpty { lines.append(Language.pick("By the app: ", "Програмою: ") + counted(local, "kind")) }
        if !tools.isEmpty { lines.append(Language.pick("Tools: ", "Інструменти: ") + counted(tools, "tool")) }
        if !services.isEmpty { lines.append(Language.pick("Outside services: ", "Зовнішні сервіси: ") + counted(services, "service")) }
        if !approvals.isEmpty {
            let yes = approvals.filter { ($0["allowed"] as? NSNumber)?.boolValue == true }.count
            lines.append(Language.pick("Approvals: \(yes) allowed, \(approvals.count - yes) denied.", "Дозволи: надано \(yes), відхилено \(approvals.count - yes)."))
        }
        if let first = middle("first_ms", done), let whole = middle("ms", done) {
            lines.append(Language.pick(String(format: "Typical reply: first words %.1f s, complete %.1f s.", first / 1000, whole / 1000), String(format: "Типова відповідь: перші слова %.1f с, уся %.1f с.", first / 1000, whole / 1000)))
        }
        if let heard = middle("ms", of("whisper")) { lines.append(Language.pick(String(format: "Whisper: typically %.1f s.", heard / 1000), String(format: "Whisper: зазвичай %.1f с.", heard / 1000))) }
        let input = total("input", done), cached = total("cached", done), output = total("output", done), cost = total("cost", done) + total("cost", builds)
        if input + output + cached > 0 { lines.append(Language.pick("Tokens: \(Int(input)) in, \(Int(cached)) from cache, \(Int(output)) out.", "Токени: \(Int(input)) на вхід, \(Int(cached)) з кешу, \(Int(output)) на вихід.")) }
        if !builds.isEmpty { lines.append(Language.pick("Builder tasks: \(builds.count).", "Завдань будівельника: \(builds.count).")) }
        if cost > 0 { lines.append(Language.pick(String(format: "Cost estimate: $%.2f (movements not included).", cost), String(format: "Орієнтовна вартість: $%.2f (без рухів).", cost))) }
        return lines.joined(separator: "\n")
    }

    // Which outside service a tool of the assistant's reaches, if any.
    static func service(ofTool name: String) -> String? {
        switch name {
        case "WebSearch": return "web search"
        case "WebFetch": return "web page"
        case "mcp__mac__look_up": return "Wikipedia"
        default:
            guard name.hasPrefix("mcp__"), !name.hasPrefix("mcp__mac__") else { return nil }
            return "connector " + (name.dropFirst(5).components(separatedBy: "__").first ?? "")
        }
    }
}
