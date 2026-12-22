import Foundation
import Combine
import Security

// A key the user gave for an outside service, kept in the login Keychain, never in the defaults or a file.
final class KeychainKey: @unchecked Sendable {
    let service: String, account: String
    init(service: String, account: String) { self.service = service; self.account = account }
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }
    // A test copy never touches the login Keychain, which holds the user's real key (reading it made macOS ask, and a
    // self-test waited on that question): its key is kept in memory only.
    #if SELFTEST
    var testKey = ""
    #endif
    func read() -> String {
        #if SELFTEST
        return testKey
        #else
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
        #endif
    }
    var saved: Bool { !read().isEmpty }
    @discardableResult func save(_ key: String) -> Bool {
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
    func delete() {
        #if SELFTEST
        testKey = ""
        #else
        SecItemDelete(query as CFDictionary)
        #endif
    }
}
// The judge's (TypeSafe's Jev): it goes to the helper in memory with the switch ("judge" message), which sends it only to TypeSafe.
let JudgeKey = KeychainKey(service: "Buddy judge key", account: "typesafe")
// For reading the user's YouTube subscriptions (YouTubeList.swift): sent only to Google.
let YouTubeKey = KeychainKey(service: "Buddy YouTube key", account: "youtube")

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
