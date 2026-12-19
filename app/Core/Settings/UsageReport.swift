import SwiftUI

// Only aggregates leave the worker. Do not retain request text, names or raw log entries.
struct UsageReport: Sendable {
    let turns, input, reads, output, large, compactions, allowance, lookUnits, lookRollovers, quick: Int
    let first, context, tools, judge, compactTime: Int?
    let starts, resumes, reused: Int
    var cachePercent: Int? {
        let all = Double(input) + Double(reads)
        return all > 0 ? Int((100 * Double(reads) / all).rounded()) : nil
    }
    init(_ rows: [[String: Any]]) {
        typealias Row = [String: Any]
        func events(_ name: String) -> [Row] { rows.filter { $0["event"] as? String == name } }
        func values(_ group: [Row], _ key: String) -> [Int] {
            group.compactMap { ($0[key] as? NSNumber)?.intValue }.filter { $0 >= 0 }
        }
        func median(_ group: [Row], _ key: String) -> Int? {
            let sorted = values(group, key).sorted()
            guard !sorted.isEmpty else { return nil }
            let lo = sorted[(sorted.count - 1) / 2], hi = sorted[sorted.count / 2]
            return lo + (hi - lo) / 2
        }
        let done = events("done"), snapshots = events("context"), compacted = events("compacted")
        let looks = events("look"), fast = events("quick")
        turns = done.count
        input = values(done, "input").reduce(0,+) // Includes cache writes.
        reads = values(done, "cached").reduce(0,+)
        output = values(done, "output").reduce(0,+)
        large = values(done, "input").filter { $0 >= 20000 }.count
        starts = done.filter { $0["by"] as? String == "start" }.count
        resumes = done.filter { $0["by"] as? String == "resume" }.count
        reused = done.filter { $0["by"] as? String == "reuse" }.count
        first = median(done, "first_ms")
        judge = median(done + fast, "waited")
        quick = fast.count
        context = median(snapshots, "total")
        tools = median(snapshots, "mac")
        compactions = compacted.count
        compactTime = median(compacted, "compact_ms")
        let charges = events("spent").filter { $0["kind"] as? String == "look" }
        lookUnits = values(charges.isEmpty ? looks : charges, "tokens").reduce(0,+)
        allowance = UsageLog.backgroundUnits(rows)
        lookRollovers = looks.filter { $0["by"] as? String == "size" }.count
    }
}

struct UsageReportButton: View {
    private final class Dialog: ObservableObject { @Published var showing = false }
    @StateObject private var dialog = Dialog()
    let sharing: Bool
    var body: some View {
        Button(Language.pick("View usage…", "Показати використання…")) { dialog.showing = true }
            .disabled(sharing)
            .onChange(of: sharing) { _, hidden in if hidden { dialog.showing = false } }
            .sheet(isPresented: $dialog.showing) {
                if !sharing { UsageSheet() }
            }
    }
}

private struct UsageSheet: View {
    @Environment(\.dismiss) private var dismiss
    private final class Sample: ObservableObject {
        @Published var days = 1
        @Published var report: UsageReport?
    }
    @StateObject private var sample = Sample()
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(Language.pick("Buddy usage", "Використання Buddy")).font(.title2.bold())
                Spacer()
                Picker("", selection: $sample.days) {
                    Text(Language.pick("Today", "Сьогодні")).tag(1)
                    Text(Language.pick("7 days", "7 днів")).tag(7)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            if let report = sample.report {
                if report.turns + report.allowance + report.quick == 0 {
                    Text(Language.pick("No usage recorded for this period. Turn on Debug log to collect future samples.",
                                       "Немає даних за цей період. Увімкніть журнал налагодження для подальших вимірювань."))
                        .fixedSize(horizontal: false, vertical: true)
                } else { UsageDetails(report: report) }
            } else { ProgressView().frame(maxWidth: .infinity) }
            HStack {
                Text(Language.pick("Local debug samples only. Subscription usage is separate.",
                                   "Лише дані локального журналу. Ліміти підписки обліковуються окремо."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button(Language.pick("Done", "Готово")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22).frame(width: 480)
        .task(id: sample.days) {
            sample.report = nil
            let days = sample.days
            let result = await Task.detached(priority: .utility) {
                UsageReport(UsageLog.standard.entries(days: days))
            }.value
            if !Task.isCancelled { sample.report = result }
        }
    }
}

struct UsageDetails: View {
    let report: UsageReport
    private func ms(_ n: Int?) -> String { n.map { "\($0.formatted()) " + Language.pick("ms","мс") } ?? "—" }
    private func row(_ en: String, _ uk: String, _ value: String) -> some View {
        HStack {
            Text(Language.pick(en,uk)).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit()
        }
    }
    var body: some View {
        let r = report
        VStack(alignment: .leading, spacing: 7) {
            Text(Language.pick("Conversation", "Розмова")).font(.headline)
            row("Logged turns", "Записано запитів", r.turns.formatted())
            row("Median time to first text", "Медіана часу до першого тексту", ms(r.first))
            row("New input / output tokens", "Нові вхідні / вихідні токени", "\(r.input.formatted()) / \(r.output.formatted())")
            if let percent = r.cachePercent {
                row("Input read from cache", "Вхідні дані з кешу", "\(r.reads.formatted())  ·  \(percent)%")
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.16))
                        Capsule().fill(Color.accentColor).frame(width: proxy.size.width * CGFloat(percent) / 100)
                    }
                }.frame(height: 5).accessibilityHidden(true)
            }
            row("Turns with 20,000+ new tokens", "Запити з 20 000+ нових токенів", r.large.formatted())
            if r.starts + r.resumes + r.reused > 0 {
                row("Known starts / resumes / reuses", "Нові / відновлені / поточні запити", "\(r.starts) / \(r.resumes) / \(r.reused)")
            }
            Divider()
            Text(Language.pick("Context and response time", "Контекст і час відповіді")).font(.headline)
            row("Median context size", "Медіанний розмір контексту", r.context?.formatted() ?? "—")
            row("Median Mac tool tokens", "Медіана токенів інструментів Mac", r.tools?.formatted() ?? "—")
            row("Summaries / median time", "Підсумки / медіана часу", "\(r.compactions)  ·  \(ms(r.compactTime))")
            row("Quick replies / median wait for Jev", "Швидкі відповіді / очікування Jev", "\(r.quick)  ·  \(ms(r.judge))")
            Divider()
            Text(Language.pick("Background allowance", "Фоновий ліміт")).font(.headline)
            row("Units used", "Використано одиниць", r.allowance.formatted())
            row("Of those, background looks", "З них на фонові огляди", r.lookUnits.formatted())
            row("Restarts at context limit", "Перезапуски через розмір контексту", r.lookRollovers.formatted())
        }
    }
}
