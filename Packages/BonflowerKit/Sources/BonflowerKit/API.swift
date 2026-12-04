import Foundation

public enum APIError: Error, Equatable {
    /// 401: the token was signed out or revoked. The widget asks you to open the app.
    case signedOut
    case http(Int)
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
    /// Picks the challenge to show and builds its summary. The order: the open challenge if it's live, else any live
    /// one, else one starting soon, else the most recently ended.
    public static func load(credentials: Credentials?, api: BonflowerAPI = BonflowerAPI(), now: Date = Date()) async -> LoadResult {
        guard let creds = credentials, creds.isSignedIn else { return .signedOut }
        let journeyId: String?
        do {
            journeyId = try await pickJourney(creds: creds, api: api)
        } catch APIError.signedOut {
            return .signedOut
        } catch {
            journeyId = creds.current   // /api/home unreachable: fall back to the open challenge
        }
        guard let jid = journeyId, let token = creds.tokens[jid] else {
            return journeyId == nil ? .noChallenge : .offline(SummaryCache.load())
        }
        do {
            let board = try await api.board(token: token)
            guard let s = TodaySummary(board: board, now: now) else { return .noChallenge }
            SummaryCache.save(s)
            return .summary(s)
        } catch APIError.signedOut {
            return .signedOut
        } catch {
            return .offline(SummaryCache.load())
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
