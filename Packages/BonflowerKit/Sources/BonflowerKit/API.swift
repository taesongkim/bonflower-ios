import Foundation

public enum APIError: Error, Equatable {
    /// 401: the token was signed out or revoked. The widget asks you to open the app.
    case signedOut
    case http(Int)
    /// A 4xx with the server's error code (dayClosed, needsFinal, paused, badStatus…).
    case refused(Int, String?)
    case badResponse
}

/// A tiny client for the two read routes the widget uses. Bearer tokens, JSON, no cookies.
public struct BonflowerAPI: Sendable {
    public static let defaultBase = URL(string: "https://bonflower.com")!

    public var base: URL
    public var session: URLSession

    public init(base: URL = BonflowerAPI.defaultBase, session: URLSession = .shared) {
        self.base = base
        self.session = session
    }

    public func home(token: String) async throws -> HomeResponse { try await get("/api/home", token: token) }
    public func board(token: String) async throws -> BoardResponse { try await get("/api/board", token: token) }

    /// PUT /api/me/entries: log one cell (done | skip | fail). Throws APIError.refused with the server's code on a 4xx.
    public func setEntry(token: String, commitmentId: String, date: String, status: String) async throws {
        var req = URLRequest(url: base.appendingPathComponent("api/me/entries"))
        req.httpMethod = "PUT"
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("BonflowerWidget/1", forHTTPHeaderField: "X-Bonflower-Client")
        req.timeoutInterval = 15
        req.httpBody = try JSONSerialization.data(withJSONObject: ["commitmentId": commitmentId, "date": date, "status": status])
        let (data, res) = try await session.data(for: req)
        guard let http = res as? HTTPURLResponse else { throw APIError.badResponse }
        if http.statusCode == 401 { throw APIError.signedOut }
        guard (200..<300).contains(http.statusCode) else {
            let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            let code = body?["error"] as? String   // http.ts errorResponse: { error: code, message }
            throw APIError.refused(http.statusCode, code)
        }
    }

    func get<T: Decodable>(_ path: String, token: String) async throws -> T {
        var req = URLRequest(url: base.appendingPathComponent(String(path.dropFirst())))
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("BonflowerWidget/1", forHTTPHeaderField: "X-Bonflower-Client")
        req.timeoutInterval = 15
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, res) = try await session.data(for: req)
        guard let http = res as? HTTPURLResponse else { throw APIError.badResponse }
        if http.statusCode == 401 { throw APIError.signedOut }
        guard (200..<300).contains(http.statusCode) else { throw APIError.http(http.statusCode) }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw APIError.badResponse }
    }
}

/// What a widget refresh found.
public enum LoadResult: Equatable, Sendable {
    case summary(TodaySummary)
    /// Signed out, or never signed in inside the app.
    case signedOut
    /// Signed in, but in no challenge right now.
    case noChallenge
    /// Couldn't reach the server; the last good summary if there is one.
    case offline(TodaySummary?)
}

public enum WidgetLoader {
    /// Builds the summary of `journeyId` when a widget was set to one (Edit Widget › Challenge), else picks the
    /// challenge to show: the open challenge if it's live, else any live one, else one starting soon, else the most
    /// recently ended.
    public static func load(credentials: Credentials?, journeyId chosen: String? = nil, api: BonflowerAPI = BonflowerAPI(),
                            now: Date = Date()) async -> LoadResult {
        guard let creds = credentials, creds.isSignedIn else { return .signedOut }
        let journeyId: String?
        if let chosen {
            // A challenge this phone no longer holds a sign-in for (left it, or signed in again without it).
            guard creds.tokens[chosen] != nil else { return .noChallenge }
            journeyId = chosen
        } else {
            do {
                journeyId = try await pickJourney(creds: creds, api: api)
            } catch APIError.signedOut {
                return .signedOut
            } catch {
                journeyId = creds.current   // /api/home unreachable: fall back to the open challenge
            }
        }
        guard let jid = journeyId, let token = creds.tokens[jid] else {
            return journeyId == nil ? .noChallenge : .offline(SummaryCache.load(journeyId))
        }
        do {
            let board = try await api.board(token: token)
            guard let s = TodaySummary(board: board, now: now) else { return .noChallenge }
            SummaryCache.save(s)
            return .summary(s)
        } catch APIError.signedOut {
            return .signedOut
        } catch {
            return .offline(SummaryCache.load(jid))
        }
    }

    /// The challenges this phone can show, for the widget's picker: name and id, live ones first. Falls back to the
    /// saved copies when /api/home can't be reached.
    public static func challenges(credentials: Credentials?, api: BonflowerAPI = BonflowerAPI()) async -> [(id: String, name: String)] {
        guard let creds = credentials, let token = creds.homeToken else { return [] }
        let have = Set(creds.tokens.keys)
        if let home = try? await api.home(token: token) {
            let rank = ["live": 0, "lobby": 1]
            return home.spaces.filter { have.contains($0.id) }
                .sorted { (rank[$0.state ?? ""] ?? 2, $0.name ?? "") < (rank[$1.state ?? ""] ?? 2, $1.name ?? "") }
                .map { ($0.id, $0.name ?? "Challenge") }
        }
        return SummaryCache.known().filter { have.contains($0.id) }
    }

    /// A choice picked in the widget (one write: the widget never changes a logged cell). The cached summary changes
    /// first and `changed` runs, so the widget can redraw from it at once; if the server says no, the cache goes back.
    /// The board itself is fetched again later, quietly.
    @discardableResult
    public static func log(journeyId: String, commitmentId: String, day: String, status: String,
                           credentials: Credentials?, api: BonflowerAPI = BonflowerAPI(),
                           changed: (() -> Void)? = nil) async -> Bool {
        guard let token = credentials?.tokens[journeyId] else { return false }
        let before = SummaryCache.load(journeyId)
        if let b = before, b.journeyId == journeyId {
            SummaryCache.save(b.setting(status, commitment: commitmentId, on: day))
            changed?()
        }
        do {
            try await api.setEntry(token: token, commitmentId: commitmentId, date: day, status: status)
            return true
        } catch {
            if let before { SummaryCache.save(before) }
            return false
        }
    }

    static func pickJourney(creds: Credentials, api: BonflowerAPI) async throws -> String? {
        guard let token = creds.homeToken else { return nil }
        let home = try await api.home(token: token)
        return choose(spaces: home.spaces, current: creds.current, haveTokenFor: Set(creds.tokens.keys))
    }

    /// Only challenges this phone holds a member token for can be read (the board route needs one).
    static func choose(spaces: [HomeResponse.Space], current: String?, haveTokenFor: Set<String>) -> String? {
        let usable = spaces.filter { haveTokenFor.contains($0.id) }
        if let c = current, usable.contains(where: { $0.id == c && $0.state == "live" }) { return c }
        if let live = usable.first(where: { $0.state == "live" }) { return live.id }
        if let lobby = usable.filter({ $0.state == "lobby" }).min(by: { ($0.startDate ?? "") < ($1.startDate ?? "") }) { return lobby.id }
        return usable.max(by: { ($0.endDate ?? "") < ($1.endDate ?? "") })?.id
    }
}
