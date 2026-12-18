import Foundation
import Security

enum Keychain {
    private static let service = "com.stoicpeaktech.mintyview"

    static func set(_ value: String, for key: String) {
        let data = Data(value.utf8)
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(base as CFDictionary)
        var add = base
        add[kSecValueData as String] = data
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(_ key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}

struct ConnectionConfig {
    let baseURL: URL
    let token: String

    private static let urlKey = "mintyViewURL"
    private static let tokenKey = "mintyViewToken"

    static func load() -> ConnectionConfig? {
        guard let s = UserDefaults.standard.string(forKey: urlKey),
              let url = URL(string: s),
              let token = Keychain.get(tokenKey), !token.isEmpty else { return nil }
        return ConnectionConfig(baseURL: url, token: token)
    }

    static func save(urlString: String, token: String) -> Bool {
        var s = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "http://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        guard URL(string: s) != nil else { return false }
        UserDefaults.standard.set(s, forKey: urlKey)
        Keychain.set(token.trimmingCharacters(in: .whitespacesAndNewlines), for: tokenKey)
        return true
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: urlKey)
        Keychain.delete(tokenKey)
    }

    static var savedURLString: String { UserDefaults.standard.string(forKey: urlKey) ?? "" }
}
