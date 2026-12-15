// Cards the assistant asks to show. They are plain data: this file decides how they look, and
// every string is drawn verbatim (no links, no markup).
import SwiftUI
import Charts
import WebKit

struct Card {
    struct Item: Identifiable { let id: Int; let text, detail, when: String }
    struct Point: Identifiable { let id: Int; let label: String; let value: Double }
    let kind, title, note: String
    var items: [Item] = []
    var columns: [String] = []
    var rows: [[String]] = []
    var points: [Point] = []
    var line = false
    var unit = ""
    var caption = ""
    var picture: NSImage?
    var html = ""
    var height = 200.0

    // Returns nil for anything it can't draw.
    init?(_ m: [String: Any]) {
        let string = { (d: [String: Any], key: String) in d[key] as? String ?? "" }
        kind = string(m, "kind"); title = string(m, "title"); note = string(m, "note")
        items = (m["items"] as? [[String: Any]] ?? []).enumerated().map {
            Item(id: $0.offset, text: string($0.element, "text"), detail: string($0.element, "detail"), when: string($0.element, "when"))
        }
        columns = m["columns"] as? [String] ?? []
        rows = (m["rows"] as? [[String]] ?? []).filter { [count = columns.count] in $0.count == count }
        points = (m["points"] as? [[String: Any]] ?? []).enumerated().compactMap {
            guard let v = ($0.element["value"] as? NSNumber)?.doubleValue, v.isFinite else { return nil }
            return Point(id: $0.offset, label: string($0.element, "label"), value: v)
        }
        line = string(m, "style") == "line"; unit = string(m, "unit")
        caption = string(m, "caption")
        if let encoded = m["image"] as? String, let data = Data(base64Encoded: encoded) { picture = NSImage(data: data) }
        html = string(m, "html")
        height = min(300, max(80, (m["height"] as? NSNumber)?.doubleValue ?? 200))
        switch kind {
        case "picture": if picture == nil { return nil }
        case "view": if html.isEmpty { return nil }
        case "list", "agenda": if items.isEmpty { return nil }
        case "table": if columns.isEmpty || rows.isEmpty { return nil }
        case "chart": if points.isEmpty { return nil }
        default: return nil
        }
    }
}

struct CardView: View {
    let card: Card

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: card.title).font(.system(size: 13, weight: .semibold, design: .rounded))
            switch card.kind {
            case "picture":
                if let picture = card.picture {
                    Image(nsImage: picture).resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 230).clipShape(.rect(cornerRadius: 10))
                }
                if !card.caption.isEmpty { Text(verbatim: card.caption).font(.system(size: 11)).foregroundStyle(.secondary) }
            case "view":
                LockedWebView(html: card.html).frame(height: card.height).clipShape(.rect(cornerRadius: 10))
            case "table": table
            case "chart": chart
            default: list
            }
            if !card.note.isEmpty { Text(verbatim: card.note).font(.system(size: 10)).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(card.items) { item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if card.kind == "agenda" {
                        Text(verbatim: item.when).font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.orange).frame(width: 84, alignment: .leading)
                    } else {
                        Circle().fill(.orange).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 2 }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: item.text).font(.system(size: 12, design: .rounded))
                        if !item.detail.isEmpty { Text(verbatim: item.detail).font(.system(size: 10)).foregroundStyle(.secondary) }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var table: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 10, verticalSpacing: 4) {
            GridRow {
                ForEach(Array(card.columns.enumerated()), id: \.offset) { Text(verbatim: $0.element).font(.system(size: 11, weight: .semibold)) }
            }
            Divider()
            ForEach(Array(card.rows.enumerated()), id: \.offset) { row in
                GridRow {
                    ForEach(Array(row.element.enumerated()), id: \.offset) {
                        Text(verbatim: $0.element).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var chart: some View {
        Chart(card.points) { p in
            if card.line {
                LineMark(x: .value("", p.id), y: .value(card.unit, p.value)).foregroundStyle(.orange)
                PointMark(x: .value("", p.id), y: .value(card.unit, p.value)).foregroundStyle(.orange)
            } else {
                // A fixed width: on a numeric axis a ratio width comes out as nothing.
                BarMark(x: .value("", p.id), y: .value(card.unit, p.value), width: .fixed(min(32, 190 / CGFloat(card.points.count)))).foregroundStyle(.orange)
            }
        }
        // Positions are numbers, so equal labels stay separate; at most six labels, so they stay readable.
        .chartXScale(domain: -0.6 ... Double(card.points.count) - 0.4)
        .chartXAxis {
            AxisMarks(values: Array(stride(from: 0, to: card.points.count, by: max(1, (card.points.count + 5) / 6)))) { v in
                AxisValueLabel(centered: false, anchor: .top) {
                    if let i = v.as(Int.self), card.points.indices.contains(i) { Text(verbatim: card.points[i].label) }
                }
            }
        }
        .chartYAxisLabel(card.unit)
        .frame(height: 140)
    }
}

// Shows generated HTML as a still picture. Scripts are off, every address is blocked both by a
// content rule and by the page's security policy, links go nowhere, and nothing is stored.
@MainActor final class WebLock: NSObject, WKNavigationDelegate {
    static let policy = "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; style-src 'unsafe-inline'; img-src data:\">"
        + "<meta http-equiv=\"x-dns-prefetch-control\" content=\"off\">"
    // One rule per scheme: content-blocker patterns don't support "this or that".
    private static let rules = "[" + ["^https?:", "^wss?:", "^ftp:", "^file:"]
        .map { #"{"trigger":{"url-filter":""# + $0 + #""},"action":{"type":"block"}}"# }.joined(separator: ",") + "]"
    private var loaded = false
    var shown: String?
    var finished: (() -> Void)?

    static func makeView() -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        return WKWebView(frame: NSRect(x: 0, y: 0, width: 312, height: 200), configuration: configuration)
    }

    func load(_ html: String, into view: WKWebView) {
        guard shown != html else { return }
        shown = html; loaded = false
        view.navigationDelegate = self
        // Nothing is loaded unless the blocking rule is in place.
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "no-network", encodedContentRuleList: Self.rules) { list, error in
            MainActor.assumeIsolated {
                guard let list else { NSLog("The web view stays empty: %@", String(describing: error)); return }
                view.configuration.userContentController.add(list)
                view.loadHTMLString(Self.policy + "<style>body{margin:8px;font:13px -apple-system;background:#fff;color:#1d1d1f}</style>" + html, baseURL: nil)
            }
        }
    }

    // Only the one load made above; no redirects, refreshes or link clicks.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        let ours = !loaded && action.request.url?.absoluteString == "about:blank"
        if ours { loaded = true }
        decisionHandler(ours ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finished?() }
}

struct LockedWebView: NSViewRepresentable {
    let html: String
    func makeCoordinator() -> WebLock { WebLock() }
    func makeNSView(context: Context) -> WKWebView { WebLock.makeView() }
    func updateNSView(_ view: WKWebView, context: Context) { context.coordinator.load(html, into: view) }
}
