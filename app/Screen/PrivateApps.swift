import AppKit
import Combine

// Apps never pictured: a look at the screen leaves their windows out, as it leaves out the
// assistant's own, and reads none of their controls when one is in front. The list starts with the known kinds
// (password managers, Keychain, private messages) in assistant/config/config.json ("privateApps", the start of each
// app's bundle id); the user's own list, edited in Settings, replaces it.
enum PrivateApps {
    static let key = "privateApps"
    static var list: [String] { Setup.strings(key).filter { !$0.isEmpty }.prefix(100).map { $0 } }
    static func covers(_ bundle: String?, in list: [String] = list) -> Bool {
        guard let b = bundle?.lowercased(), !b.isEmpty else { return false }
        return list.contains { b.hasPrefix($0.lowercased()) }
    }
    // A name to show for a bundle id: the app's own if it is installed, else the id.
    static func name(_ id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
    // Apps open now that could be added.
    static func running(except list: [String]) -> [(id: String, name: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            .compactMap { a in a.bundleIdentifier.map { (id: $0, name: a.localizedName ?? $0) } }
            .filter { !covers($0.id, in: list) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

// What Settings shows: the list as it is kept.
final class PrivateAppsForm: ObservableObject {
    @Published var list = PrivateApps.list
    @MainActor func save(_ next: [String]) {
        if Setup.set(PrivateApps.key, next) {
            list = PrivateApps.list
            TimeBook.shared.exclude { PrivateApps.covers($0, in: list) }
        }
    }
}
