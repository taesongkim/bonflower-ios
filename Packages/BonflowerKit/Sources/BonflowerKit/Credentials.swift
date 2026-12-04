import Foundation
#if canImport(Security)
import Security
#endif

/// The web app's sign-in, copied out of its localStorage by the host app: `bf.tokens` ({journeyId: memberToken}),
/// `bf.current` (the open challenge) and `bf.acct` (the account session, when there is one).
public struct Credentials: Codable, Equatable, Sendable {
    public var tokens: [String: String]
    public var current: String?
    public var account: String?

    public init(tokens: [String: String], current: String?, account: String?) {
        self.tokens = tokens
        self.current = current
        self.account = account
    }

    /// From the raw localStorage strings. `bf.tokens` is a JSON object; `bf.acct` is either a bare token or a JSON
    /// object with a `token` field, depending on the web app's version, so both are accepted.
    public init(rawTokens: String?, rawCurrent: String?, rawAccount: String?) {
        var tokens: [String: String] = [:]
        if let raw = rawTokens, let data = raw.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for (k, v) in obj { if let s = v as? String, !s.isEmpty { tokens[k] = s } }
        }
        var account: String? = nil
        if let raw = rawAccount, !raw.isEmpty {
            if let data = raw.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                account = obj["token"] as? String
            } else {
                account = raw
            }
        }
        self.init(tokens: tokens, current: rawCurrent.flatMap { $0.isEmpty ? nil : $0 }, account: account)
    }

    public var isSignedIn: Bool { !tokens.isEmpty || account != nil }
    /// A token /api/home accepts: the account session first, else the open challenge's, else any.
    public var homeToken: String? { account ?? current.flatMap { tokens[$0] } ?? tokens.values.first }
}

/// Where the sign-in lives on the phone: the Keychain, in an access group both the app and the widget hold
/// (keychain-access-groups in both entitlements files; the first group there is the default for every query below).
/// Readable after the first unlock since boot, so the widget can refresh while the phone is locked.
public enum CredentialStore {
    static let service = "com.bonflower.ios.credentials"
    static let account = "web"

    public static func load() -> Credentials? {
        #if canImport(Security)
        var q = baseQuery()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(Credentials.self, from: data)
        #else
        return nil
        #endif
    }

    /// Saves, or deletes when signed out. Returns true when what's stored changed.
    @discardableResult
    public static func save(_ c: Credentials?) -> Bool {
        #if canImport(Security)
        let old = load()
        guard old != c else { return false }
        SecItemDelete(baseQuery() as CFDictionary)
        guard let c, c.isSignedIn, let data = try? JSONEncoder().encode(c) else { return true }
        var q = baseQuery()
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
        return true
        #else
        return false
        #endif
    }

    #if canImport(Security)
    private static func baseQuery() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
    #endif
}

/// The last good summary, in the App Group's shared defaults, for the widget to show when it can't reach the server.
/// No titles of anyone else's rows are ever in it (the board never sends a friend's private titles).
public enum SummaryCache {
    public static let appGroup = "group.com.bonflower.ios"
    static let key = "lastSummary.v1"

    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }

    public static func load() -> TodaySummary? {
        guard let data = defaults.data(forKey: key) else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return try? d.decode(TodaySummary.self, from: data)
    }

    public static func save(_ s: TodaySummary?) {
        guard let s else { defaults.removeObject(forKey: key); return }
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        if let data = try? e.encode(s) { defaults.set(data, forKey: key) }
    }
}
