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

/// The last good summary of each challenge, for the widget to show when it can't reach the server (and for redraws
/// right after a tap). Kept in the same shared Keychain group as the sign-in (no App Group needed). No titles of
/// anyone else's rows are ever in it: the board never sends a friend's private titles.
public enum SummaryCache {
    static let service = "com.bonflower.ios.summary"

    /// One item holds every challenge's copy; `latest` is the last one saved.
    struct Store: Codable {
        var latest: String?
        var byJourney: [String: TodaySummary] = [:]
    }

    static func read() -> Store {
        guard let data = KeychainItem.read(service: service) else { return Store() }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        if let store = try? d.decode(Store.self, from: data) { return store }
        // Builds up to 12 kept a single summary.
        if let one = try? d.decode(TodaySummary.self, from: data) { return Store(latest: one.journeyId, byJourney: [one.journeyId: one]) }
        return Store()
    }

    static func write(_ store: Store?) {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        KeychainItem.write(service: service, data: store.flatMap { $0.byJourney.isEmpty ? nil : try? e.encode($0) })
        if let store, !store.byJourney.isEmpty { AvatarCache.keep(store.byJourney.values.flatMap(\.everyone)) } else { AvatarCache.clear() }
    }

    /// The saved copy of `journeyId`, or of the last challenge saved when it's nil.
    public static func load(_ journeyId: String? = nil) -> TodaySummary? {
        let store = read()
        guard let id = journeyId ?? store.latest, var s = store.byJourney[id] else { return nil }
        // Faces come back from their own files, so a redraw from the saved copy still shows everyone's drawing.
        s.friends = s.friends.map { var f = $0; f.avatar = AvatarCache.load(f.id); return f }
        if let id = s.me?.id { s.me?.avatar = AvatarCache.load(id) }
        return s
    }

    /// Saves one challenge's copy; nil forgets every challenge (signed out).
    public static func save(_ s: TodaySummary?) {
        guard let s else { write(nil); return }
        var store = read()
        store.byJourney[s.journeyId] = s
        store.latest = s.journeyId
        write(store)
    }

    /// The challenges there's a saved copy of, by name (the widget's challenge picker uses it offline).
    public static func known() -> [(id: String, name: String)] {
        read().byJourney.values.map { ($0.journeyId, $0.challengeName) }.sorted { $0.name < $1.name }
    }
}

/// When the app was last left (it may have changed cells there). The widget skips its saved copy and fetches the
/// board when the app was used after its last tap, so a change made in the app (a cell cleared, say) shows at once.
public enum AppActivity {
    static let service = "com.bonflower.ios.appActivity"

    public static func markUsed(_ at: Date = Date()) {
        KeychainItem.write(service: service, data: String(at.timeIntervalSince1970).data(using: .utf8))
    }

    public static var lastUsed: Date? {
        KeychainItem.read(service: service).flatMap { String(data: $0, encoding: .utf8) }.flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
    }
}

/// Everyone's drawings, one small file each in the widget's own Caches folder (too big for the Keychain item, and
/// not secret: they're the faces the board shows). Rewritten only when a drawing changes.
public enum AvatarCache {
    static var folder: URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("avatars", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func file(_ id: String) -> URL? {
        let safe = id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        guard !safe.isEmpty else { return nil }
        return folder?.appendingPathComponent(safe)
    }

    public static func load(_ id: String) -> Data? { file(id).flatMap { try? Data(contentsOf: $0) } }

    /// Saves these people's drawings and forgets anyone else's.
    public static func keep(_ people: [TodaySummary.Friend]) {
        guard let dir = folder else { return }
        var keepNames = Set<String>()
        for p in people {
            guard let url = file(p.id) else { continue }
            keepNames.insert(url.lastPathComponent)
            if let data = p.avatar {
                if (try? Data(contentsOf: url)) != data { try? data.write(to: url, options: .atomic) }
            } else {
                try? FileManager.default.removeItem(at: url)
            }
        }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [] where !keepNames.contains(name) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
        }
    }

    public static func clear() {
        if let dir = folder { try? FileManager.default.removeItem(at: dir) }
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
