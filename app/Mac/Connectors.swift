// Connectors as the app shows them. Which ones are switched off, and which read-only tools the user
// has freed from asking, are the app's own settings.
import Foundation

struct Connector: Identifiable, Equatable {
    var id: String { key }
    var name: String, key: String, status: String
    var account: Bool           // from the claude.ai account
    var tools: Int

    init(_ m: [String: Any]) {
        name = m["name"] as? String ?? ""; key = m["key"] as? String ?? ""; status = m["status"] as? String ?? ""
        account = m["account"] as? Bool ?? false; tools = m["tools"] as? Int ?? 0
    }

    var state: String {
        switch status {
        case "connected": return Language.pick("connected, \(tools) tools", "підключено, інструментів: \(tools)")
        case "needs-auth": return Language.pick("needs sign-in", "потрібен вхід")
        case "failed": return Language.pick("couldn't connect", "не вдалося підключитися")
        case "pending": return Language.pick("connecting...", "підключається...")
        default: return status
        }
    }
}

enum Connectors {
    static var off: [String] { UserDefaults.standard.stringArray(forKey: "connectorsOff") ?? [] }
    static var freed: [String] { UserDefaults.standard.stringArray(forKey: "freedTools") ?? [] }

    // A tool of a connector, not of the assistant itself.
    static func isConnectorTool(_ name: String) -> Bool { name.hasPrefix("mcp__") && !name.hasPrefix("mcp__mac__") }

    // The assistant's own actions that may be allowed from now on with "Always", as in Claude Code:
    // each acts only on this Mac and can be undone. Never offered: Shortcuts (they can do anything), opening
    // a web link (it can carry words away to any site), quitting apps, the builder, shell commands and edits.
    // Following a page has a key of its own: the follow tool's other kinds (a topic,
    // a connector) cost tokens and always ask.
    static let followPage = "mcp__mac__follow_page"
    static let freeableActions: Set<String> = ["mcp__mac__open_map", "mcp__mac__look_up", "mcp__mac__open_file", "mcp__mac__watch_start", "mcp__mac__reminder_create",
        "mcp__mac__calendar_create_event", "mcp__mac__remember", "mcp__mac__repertoire_change", "mcp__mac__move_note", followPage]
    // What "Always" is kept under for a card: a follow of a page by its own key, any other by the tool's name.
    static func freeKey(_ tool: String, page: Bool) -> String { tool == "mcp__mac__follow" && page ? followPage : tool }
    // Pages were watched with watch_start before 1.5: "Always" given to it goes on for following pages, once.
    static func carryWatchAlways() {
        guard !UserDefaults.standard.bool(forKey: "followPageCarried") else { return }
        UserDefaults.standard.set(true, forKey: "followPageCarried")
        if carried(freed) != freed { free(followPage) }
    }
    static func carried(_ freed: [String]) -> [String] { freed.contains("mcp__mac__watch_start") && !freed.contains(followPage) ? freed + [followPage] : freed }
    static func isFreeable(_ name: String, readOnly: Bool) -> Bool { (isConnectorTool(name) && readOnly) || freeableActions.contains(name) }

    static func free(_ tool: String) {
        guard isConnectorTool(tool) || freeableActions.contains(tool), !freed.contains(tool) else { return }
        UserDefaults.standard.set(freed + [tool], forKey: "freedTools")
    }

    static func set(off key: String, _ isOff: Bool) {
        UserDefaults.standard.set(isOff ? Array(Set(off + [key])).sorted() : off.filter { $0 != key }, forKey: "connectorsOff")
    }

    static func askAgain(_ tool: String) { UserDefaults.standard.set(freed.filter { $0 != tool }, forKey: "freedTools") }

    // How a connector's name is put in its tools' names (bridge/connectors.mjs serverKey).
    static func key(_ name: String) -> String { String(name.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) && $0.isASCII || $0 == "_" || $0 == "-" ? Character($0) : "_" }) }
    // The connector meant by a name the conversation gave: its name or key, or the one whose name ends with its words
    // ("Gmail" for "claude.ai Gmail", never "hub" for GitHub) when only one does. Never one switched off.
    static func named(_ wanted: String, in list: [Connector]) -> Connector? {
        let words = { (s: String) in s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty } }, w = words(wanted)
        let on = list.filter { !off.contains($0.key) }
        guard !w.isEmpty else { return nil }
        if let exact = on.first(where: { words($0.name) == w || words($0.key) == w || $0.key.lowercased() == wanted.lowercased() }) { return exact }
        let ending = on.filter { words($0.name).suffix(w.count).elementsEqual(w) }
        return ending.count == 1 ? ending[0] : nil
    }
    // The connector to look through now: there, on in Settings, and connected; else nil (the follow or count waits).
    static func usable(_ name: String, in list: [Connector]) -> Connector? {
        list.first { $0.name == name && !off.contains($0.key) && $0.status == "connected" }
    }

    // "mcp__claude_ai_Gmail__search_threads" reads as "claude ai Gmail: search threads".
    static func label(_ tool: String) -> String {
        if tool.hasPrefix("mcp__mac__") { return tool.dropFirst("mcp__mac__".count).replacingOccurrences(of: "_", with: " ") }
        let parts = tool.dropFirst(5).components(separatedBy: "__")
        return parts.map { $0.replacingOccurrences(of: "_", with: " ") }.joined(separator: ": ")
    }
}
