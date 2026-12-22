// Debug mode: off unless switched on in Settings. While on, one line per event goes to a small log
// that only the user can read: what kind of thing happened, which tools and outside services were
// used, tokens, cost estimate and times, and what the creature chose and did by itself and why not
// (its looks: scenes, faces, rests, when it looks again, what held it back), and the kind of sound Apple's classifier
// hears in what the Mac plays when it changes (its own label names: "music", "speech"). Never what was said or answered,
// search words, commands, paths or names of the user's things.
import Foundation

struct UsageLog: Sendable {
    var file: URL
    var limit = 40_000_000
    // Raw lines are kept this many days. Older days, and the oldest whole days when the file passes `limit`, are
    // summarised one line a day into `daysFile` (counts, tokens, typical times) and then removed: the user's decision,
    // so trends stay without the log growing forever.
    var keepDays = 90
    var daysFile: URL { file.deletingLastPathComponent().appending(path: file.deletingPathExtension().lastPathComponent + "-days.jsonl") }

    static var standard: UsageLog {
        UsageLog(file: Setup.log("usage.jsonl"))
    }
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "debug") }

    // Only these fields are written, whatever is passed in; text fields are short names.
    private static let words: Set<String> = ["event", "kind", "engine", "model", "tool", "service", "outcome", "scene", "then", "face", "why", "detail", "skip", "group", "read", "next", "by"]
    private static let numbers: Set<String> = ["samples", "misses", "gap_pt", "pose_changes", "slot", "pending", "holds", "sdk_total", "queue_ms", "write_ms", "render_ms", "review_ms", "repair_ms", "repairs", "review_pass", "review_reject", "review_unseen", "writer_init_ms", "writer_reused", "writer_cached", "writer_output", "turn", "voice_to_request_ms", "compact_ms", "compact_before", "compact_after", "ms", "first_ms", "sdk_text_ms", "visible_ms", "created", "judge_ms", "prefetch_ms", "input", "output", "cached", "cost", "tokens", "turns", "minutes", "ok", "allowed", "auto", "rest", "times", "round", "sure", "waited", "given", "look", "urgent", "chars", "noted", "dropped", "apps", "files", "inlined",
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

    // Lines are written and the file kept small off the main thread, in the order they came. Reading waits for them.
    private static let writer = DispatchQueue(label: "usage-log", qos: .utility)
    static func settled() { writer.sync {} }

    func add(_ fields: [String: Any], now: Date = Date()) {
        var line = Self.clean(fields)
        guard line["event"] != nil else { return }
        line["time"] = ISO8601DateFormatter().string(from: now)
        guard var data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys]) else { return }
        data.append(10)
        let written = data
        Self.writer.async { write(written, now: now) }
    }
    private func write(_ data: Data, now: Date) {
        if due(now: now, calendar: .current) { retireNow(now: now, calendar: .current) }
        if let handle = try? FileHandle(forWritingTo: file) { _ = try? handle.seekToEnd(); try? handle.write(contentsOf: data); try? handle.close() }
        else {
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600])
        }
    }

    // Cheap on every line: only the size and the first line's time are read; the whole file only when something is due.
    func retireIfDue(now: Date = Date(), calendar: Calendar = .current) {
        Self.writer.sync { if due(now: now, calendar: calendar) { retireNow(now: now, calendar: calendar) } }
    }
    private func due(now: Date, calendar: Calendar) -> Bool {
        let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
        guard size > 0 else { return false }
        var due = size > limit
        if !due, let handle = try? FileHandle(forReadingFrom: file) {
            let head = (try? handle.read(upToCount: 1000)) ?? Data(); try? handle.close()
            let first = head.split(separator: 10, maxSplits: 1, omittingEmptySubsequences: true).first.map { Data($0) } ?? Data()
            if let entry = try? JSONSerialization.jsonObject(with: first) as? [String: Any],
               let time = (entry["time"] as? String).flatMap(ISO8601DateFormatter().date(from:)) {
                due = time < Self.cutoff(now: now, keepDays: keepDays, calendar: calendar)
            } else { due = !first.isEmpty }       // an unreadable first line: tidy it away
        }
        return due
    }

    static func cutoff(now: Date, keepDays: Int, calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: -(keepDays - 1), to: calendar.startOfDay(for: now)) ?? now
    }

    // Summarise and remove the days that are due; today is never summarised (it isn't over).
    func retire(now: Date = Date(), calendar: Calendar = .current) { Self.writer.sync { retireNow(now: now, calendar: calendar) } }
    private func retireNow(now: Date, calendar: Calendar) {
        guard let data = try? Data(contentsOf: file) else { return }
        let reader = ISO8601DateFormatter(), day = DateFormatter()
        day.calendar = calendar; day.timeZone = calendar.timeZone; day.locale = Locale(identifier: "en_US_POSIX"); day.dateFormat = "yyyy-MM-dd"
        let today = day.string(from: now), cutoff = Self.cutoff(now: now, keepDays: keepDays, calendar: calendar)
        var days: [(name: String, old: Bool, lines: [Data], entries: [[String: Any]])] = []
        for raw in data.split(separator: 10) {
            let line = Data(raw)
            guard let entry = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let time = (entry["time"] as? String).flatMap(reader.date(from:)) else { continue }
            let name = day.string(from: time)
            if days.last?.name == name { days[days.count - 1].lines.append(line); days[days.count - 1].entries.append(entry) }
            else { days.append((name, time < cutoff, [line], [entry])) }
        }
        var bytes = days.reduce(0) { $0 + $1.lines.reduce(0) { $0 + $1.count + 1 } }
        var retired: [[String: Any]] = [], kept: [Data] = []
        for d in days {
            let tooBig = bytes > limit / 2 && d.name != today
            if (d.old || tooBig) && d.name != today {
                retired.append(Self.daySummary(d.name, d.entries))
                bytes -= d.lines.reduce(0) { $0 + $1.count + 1 }
            } else { kept += d.lines }
        }
        // Only today left and still too big: its newer half stays, as before.
        if bytes > limit { kept = Array(kept.suffix(max(1, kept.count / 2))) }
        if !retired.isEmpty {
            var out = Data()
            for summary in retired { if var line = try? JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys]) { line.append(10); out += line } }
            if let handle = try? FileHandle(forWritingTo: daysFile) { _ = try? handle.seekToEnd(); try? handle.write(contentsOf: out); try? handle.close() }
            else { FileManager.default.createFile(atPath: daysFile.path, contents: out, attributes: [.posixPermissions: 0o600]) }
        }
        var rest = Data(); for line in kept { rest += line; rest.append(10) }
        try? rest.write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    // One day in one line, numbers only: how many of each event, requests and how they went, tokens, typical and
    // slowest times, tools and services by name, approvals, compactions.
    // The look reports duration and diagnostics. Its charge already appears in spent.
    // Old logs without a look charge only have that diagnostic entry.
    static func backgroundUnits(_ entries: [[String: Any]]) -> Int {
        let charged = entries.filter { $0["event"] as? String == "spent" }
        let legacy = charged.contains { $0["kind"] as? String == "look" } ? [] : entries.filter { $0["event"] as? String == "look" }
        return (charged + legacy).reduce(0) { $0 + (($1["tokens"] as? NSNumber)?.intValue ?? 0) }
    }

    static func daySummary(_ date: String, _ entries: [[String: Any]]) -> [String: Any] {
        func of(_ event: String) -> [[String: Any]] { entries.filter { $0["event"] as? String == event } }
        func sum(_ key: String, _ list: [[String: Any]]) -> Int { Int(list.reduce(0) { $0 + (($1[key] as? NSNumber)?.doubleValue ?? 0) }) }
        func times(_ key: String, _ list: [[String: Any]]) -> [String: Int]? {
            let all = list.compactMap { ($0[key] as? NSNumber)?.doubleValue }.filter { $0 > 0 }.sorted()
            return all.isEmpty ? nil : ["median": Int(all[all.count / 2]), "slowest": Int(all.last!)]
        }
        func counted(_ list: [[String: Any]], _ key: String) -> [String: Int] {
            var n: [String: Int] = [:]; for e in list { if let k = e[key] as? String { n[k, default: 0] += 1 } }; return n
        }
        let done = of("done"), approvals = of("approval"), compacted = of("compacted")
        var line: [String: Any] = ["date": date, "events": counted(entries, "event"),
                                   "requests": done.count, "failed": done.filter { ($0["ok"] as? NSNumber)?.boolValue == false }.count,
                                   "tokens": ["input": sum("input", done), "created": sum("created", done), "cached": sum("cached", done), "output": sum("output", done),
                                              "own": backgroundUnits(entries)]]
        if let t = times("first_ms", done) { line["first_ms"] = t }
        if let t = times("ms", done) { line["reply_ms"] = t }
        if let t = times("ms", of("whisper")) { line["whisper_ms"] = t }
        if let t = times("compact_ms", compacted) { line["compact_ms"] = t }
        if !of("tool").isEmpty { line["tools"] = counted(of("tool"), "tool") }
        if !of("service").isEmpty { line["services"] = counted(of("service"), "service") }
        if !approvals.isEmpty { line["approvals"] = ["allowed": approvals.filter { ($0["allowed"] as? NSNumber)?.boolValue == true }.count, "asked": approvals.count] }
        return line
    }

    // Today's entries, or those of the last `days` days, today included.
    func entries(onTheDayOf now: Date = Date(), days: Int = 1, calendar: Calendar = .current) -> [[String: Any]] {
        Self.settled()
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
        let input = total("input", done), cached = total("cached", done), output = total("output", done), cost = total("cost", done.filter { $0["by"] as? String != "resume" }) + total("cost", builds)
        if input + output + cached > 0 { lines.append(Language.pick("Tokens: \(Int(input)) in, \(Int(cached)) from cache, \(Int(output)) out.", "Токени: \(Int(input)) на вхід, \(Int(cached)) з кешу, \(Int(output)) на вихід.")) }
        if !builds.isEmpty { lines.append(Language.pick("Builder tasks: \(builds.count).", "Завдань будівельника: \(builds.count).")) }
        if cost > 0 { lines.append(Language.pick(String(format: "Cost estimate: $%.2f (movements not included).", cost), String(format: "Орієнтовна вартість: $%.2f (без рухів).", cost))) }
        if done.contains(where: { $0["by"] as? String == "resume" || ($0["sdk_total"] != nil && $0["cost"] == nil) }) {
            lines.append(Language.pick("Partial estimate. Unverified session totals are excluded.", "Оцінка неповна. Неперевірені суми сеансів не враховано."))
        }
        let own = backgroundUnits(entries)
        if own > 0 { lines.append(Language.pick("Background allowance used: \(own) units.", "Використано одиниць фонового ліміту: \(own).")) }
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
