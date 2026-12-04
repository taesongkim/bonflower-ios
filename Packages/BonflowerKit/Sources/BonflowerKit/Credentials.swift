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

    public static func load() -> Credentials? {
        KeychainItem.read(service: service).flatMap { try? JSONDecoder().decode(Credentials.self, from: $0) }
    }

    /// Saves, or deletes when signed out. Returns true when what's stored changed.
    @discardableResult
    public static func save(_ c: Credentials?) -> Bool {
        let new = (c?.isSignedIn == true) ? c : nil
        guard load() != new else { return false }
        KeychainItem.write(service: service, data: new.flatMap { try? JSONEncoder().encode($0) })
        return true
    }
}

/// The last good summary, for the widget to show when it can't reach the server. Kept in the same shared Keychain
/// group as the sign-in (no App Group needed). No titles of anyone else's rows are ever in it: the board never sends
/// a friend's private titles.
public enum SummaryCache {
    static let service = "com.bonflower.ios.summary"

    public static func load() -> TodaySummary? {
        guard let data = KeychainItem.read(service: service) else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return try? d.decode(TodaySummary.self, from: data)
    }

    public static func save(_ s: TodaySummary?) {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        KeychainItem.write(service: service, data: s.flatMap { try? e.encode($0) })
    }
}

/// The empty cell the widget is asking about: a tap on an empty cell shows its choices (done, skip, didn't happen)
/// in place, and nothing is logged until one is picked. Forgotten after 90 seconds.
public struct CellSelection: Codable, Equatable, Sendable {
    public var journeyId: String
    public var commitmentId: String
    public var day: String
    public var at: Date

    public init(journeyId: String, commitmentId: String, day: String, at: Date = Date()) {
        self.journeyId = journeyId; self.commitmentId = commitmentId; self.day = day; self.at = at
    }

    public static let lifetime: TimeInterval = 90
    public var expires: Date { at.addingTimeInterval(Self.lifetime) }
}

public enum SelectionStore {
    static let service = "com.bonflower.ios.selection"

    public static func load(now: Date = Date()) -> CellSelection? {
        guard let data = KeychainItem.read(service: service),
              let s = try? JSONDecoder().decode(CellSelection.self, from: data), s.expires > now else { return nil }
        return s
    }

    public static func save(_ s: CellSelection?) {
        KeychainItem.write(service: service, data: s.flatMap { try? JSONEncoder().encode($0) })
    }
}

/// One generic-password item per service, in the default access group (the first keychain-access-groups entry,
/// shared by the app and the widget), readable after the first unlock so the widget can refresh while locked.
enum KeychainItem {
    static func read(service: String) -> Data? {
        #if canImport(Security)
        var q = query(service)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
        #else
        return nil
        #endif
    }

    static func write(service: String, data: Data?) {
        #if canImport(Security)
        SecItemDelete(query(service) as CFDictionary)
        guard let data else { return }
        var q = query(service)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
        #endif
    }

    #if canImport(Security)
    static func query(_ service: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: "v1"]
    }
    #endif
}
