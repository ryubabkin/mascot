import Foundation
import Combine
import Security

// The key for the judge (TypeSafe's Jev), kept in the login Keychain, never in the defaults or a file.
// It goes to the helper in memory with the switch ("judge" message); the helper sends it only to TypeSafe.
enum JudgeKey {
    static let service = "Buddy judge key", account = "typesafe"
    private static func query(_ name: String = service) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: name, kSecAttrAccount as String: account]
    }
    private static var query: [String: Any] { query() }
    private static func read(_ name: String) -> String {
        var q = query(name); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
    // A test copy never touches the login Keychain, which holds the user's real key (reading it made macOS ask, and a
    // self-test waited on that question): its key is kept in memory only.
    #if SELFTEST
    nonisolated(unsafe) static var testKey = ""
    #endif
    static func read() -> String {
        #if SELFTEST
        return testKey
        #else
        return read(service)
        #endif
    }
    static var saved: Bool { !read().isEmpty }
    @discardableResult static func save(_ key: String) -> Bool {
        let clean = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 400 else { return false }
        #if SELFTEST
        testKey = clean; return true
        #else
        // Replaced in place, so a failure keeps the old key.
        let data = Data(clean.utf8)
        switch SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) {
        case errSecSuccess: return true
        case errSecItemNotFound:
            var q = query; q[kSecValueData as String] = data
            q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
        default: return false
        }
        #endif
    }
    static func delete() {
        #if SELFTEST
        testKey = ""
        #else
        SecItemDelete(query as CFDictionary)
        #endif
    }
}

// What Settings shows of it: the key being typed, and whether one is kept.
final class JudgeForm: ObservableObject {
    @Published var key = ""
    @Published var saved = JudgeKey.saved
    @Published var failed = false        // the Keychain refused it
    @Published var asking = false        // switched on with no key kept, or replacing it: the field for it shows
    // A key was saved. The first was asked for by the switch, which goes on with it; a replaced one leaves the switch
    // as it is. The answer is how the switch stands now.
    func kept(on: Bool) -> Bool {
        defer { saved = true; key = ""; asking = false }
        return !saved || on
    }
}
