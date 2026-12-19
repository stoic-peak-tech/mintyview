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
        // Readable only on this device, never synced or restored onto another one.
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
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
    /// Optional second address (for example a Nabu Casa https address) used when the home address can't be reached.
    let awayURL: URL?
    let token: String

    private static let urlKey = "mintyViewURL"
    private static let awayKey = "mintyViewAwayURL"
    private static let tokenKey = "mintyViewToken"

    /// Addresses to try, in order: home first, then away.
    /// With "Use away address only" switched on in Settings, the home address is skipped (handy for testing).
    var candidates: [URL] {
        if let awayURL, UserDefaults.standard.bool(forKey: "forceAway") { return [awayURL] }
        return [baseURL] + (awayURL.map { [$0] } ?? [])
    }

    /// Undoes percent-encoding and a doubled scheme such as "https://https://host".
    static func repair(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.contains("%"), let decoded = t.removingPercentEncoding { t = decoded }
        for outer in ["https://", "http://"] {
            for inner in ["https://", "http://"] where t.hasPrefix(outer + inner) {
                t.removeFirst(outer.count)
            }
        }
        return t
    }

    /// Cleans up an address. Only plain http(s) addresses with a host are accepted.
    static func normalize(_ raw: String, defaultScheme: String = "http") -> String? {
        var s = repair(raw)
        guard !s.isEmpty else { return nil }
        if !s.contains("://") { s = defaultScheme + "://" + s }
        while s.hasSuffix("/") { s.removeLast() }
        guard let u = URL(string: s), let scheme = u.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = u.host, !host.isEmpty else { return nil }
        return s
    }

    static func load() -> ConnectionConfig? {
        guard let s = UserDefaults.standard.string(forKey: urlKey),
              let url = URL(string: repair(s)),
              let token = Keychain.get(tokenKey), !token.isEmpty else { return nil }
        let away = UserDefaults.standard.string(forKey: awayKey).flatMap { URL(string: repair($0)) }
        return ConnectionConfig(baseURL: url, awayURL: away, token: token)
    }

    static func save(urlString: String, token: String, awayURLString: String? = nil) -> Bool {
        guard let s = normalize(urlString) else { return false }
        var away: String?
        if let a = awayURLString, !a.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let n = normalize(a, defaultScheme: "https") else { return false }
            away = n
        }
        UserDefaults.standard.set(s, forKey: urlKey)
        if let away { UserDefaults.standard.set(away, forKey: awayKey) }
        else { UserDefaults.standard.removeObject(forKey: awayKey) }
        Keychain.set(token.trimmingCharacters(in: .whitespacesAndNewlines), for: tokenKey)
        return true
    }

    /// Sets or clears (empty string) the away address without touching the token.
    static func setAway(_ raw: String) -> Bool {
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            UserDefaults.standard.removeObject(forKey: awayKey)
            return true
        }
        guard let n = normalize(raw, defaultScheme: "https") else { return false }
        UserDefaults.standard.set(n, forKey: awayKey)
        return true
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: urlKey)
        UserDefaults.standard.removeObject(forKey: awayKey)
        Keychain.delete(tokenKey)
    }

    static var savedURLString: String { repair(UserDefaults.standard.string(forKey: urlKey) ?? "") }
    static var savedAwayURLString: String { repair(UserDefaults.standard.string(forKey: awayKey) ?? "") }
}
