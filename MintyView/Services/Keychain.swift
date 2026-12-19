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

    /// True if the text is really an access token (a long JWT starting "eyJ"), not an address.
    /// Catching it keeps tokens out of the settings screen and out of unencrypted storage.
    static func looksLikeToken(_ raw: String) -> Bool {
        let t = repair(raw)
        var host = t
        if let r = host.range(of: "://") { host = String(host[r.upperBound...]) }
        host = String(host.split(separator: "/", maxSplits: 1).first ?? "")
        if t.hasPrefix("eyJ") || host.hasPrefix("eyJ") { return true }
        return host.split(separator: ".").contains { $0.count > 63 }  // longer than any valid hostname part
    }

    /// A message if an address field holds something that isn't an address, otherwise nil.
    static func addressError(_ raw: String) -> String? {
        looksLikeToken(raw) ? "That looks like an access token, not an address. Put the token in the token field." : nil
    }

    /// A message if the token field holds something that isn't a token, otherwise nil.
    static func tokenError(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return (t.contains("://") || t.contains(" ")) ? "That looks like an address or text, not an access token. Paste the long-lived token from your Home Assistant profile." : nil
    }

    /// Removes any saved address that is really a token (from an earlier paste into the wrong field).
    static func purgeTokenLikeAddresses() {
        for key in [urlKey, awayKey] {
            if let v = UserDefaults.standard.string(forKey: key), looksLikeToken(v) {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }

    /// True for addresses that are normally on the home network: IP addresses, ".local" names and bare names.
    private static func looksLocal(_ s: String) -> Bool {
        var host = s.split(separator: "/", maxSplits: 1).first.map(String.init) ?? s
        if host.hasPrefix("[") { return true }  // IPv6 address
        if let colon = host.firstIndex(of: ":") { host = String(host[..<colon]) }
        host = host.lowercased()
        if host.isEmpty { return false }
        if !host.contains(".") { return true }  // for example "homeassistant"
        if host.hasSuffix(".local") { return true }
        let parts = host.split(separator: ".")
        return parts.count == 4 && parts.allSatisfy { UInt8($0) != nil }  // IPv4
    }

    /// Cleans up an address. Accepts a bare host or a pasted dashboard link and keeps only scheme://host[:port].
    /// Without a scheme, local-looking addresses get http and everything else gets https.
    static func normalize(_ raw: String, defaultScheme: String? = nil) -> String? {
        var s = repair(raw)
        guard !s.isEmpty, !looksLikeToken(s) else { return nil }
        if !s.contains("://") {
            s = (defaultScheme ?? (looksLocal(s) ? "http" : "https")) + "://" + s
        }
        guard var comps = URLComponents(string: s),
              let scheme = comps.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = comps.host, !host.isEmpty else { return nil }
        comps.scheme = scheme
        comps.user = nil
        comps.password = nil
        comps.path = ""        // drops dashboard paths such as /lovelace/0
        comps.query = nil
        comps.fragment = nil
        return comps.string
    }

    static func load() -> ConnectionConfig? {
        guard let s = UserDefaults.standard.string(forKey: urlKey), !looksLikeToken(s),
              let url = URL(string: repair(s)),
              let token = Keychain.get(tokenKey), !token.isEmpty else { return nil }
        let away = UserDefaults.standard.string(forKey: awayKey)
            .flatMap { looksLikeToken($0) ? nil : URL(string: repair($0)) }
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

    /// Replaces the home address without touching the token or the away address.
    static func setHome(_ raw: String) -> Bool {
        guard let n = normalize(raw) else { return false }
        UserDefaults.standard.set(n, forKey: urlKey)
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

    /// Saved addresses for display. A token-looking value is never shown.
    private static func shown(_ key: String) -> String {
        let v = repair(UserDefaults.standard.string(forKey: key) ?? "")
        return looksLikeToken(v) ? "" : v
    }
    static var savedURLString: String { shown(urlKey) }
    static var savedAwayURLString: String { shown(awayKey) }
}
