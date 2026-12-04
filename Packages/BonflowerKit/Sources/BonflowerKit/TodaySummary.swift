import Foundation

/// Everything one widget draws: your rows for today, the day count, lives, and which friends have logged today.
/// Codable so the last good one can be cached and shown when the network isn't there.
public struct TodaySummary: Codable, Equatable, Sendable {
    public enum Mark: String, Codable, Sendable {
        case done, skip, fail, open
    }

    public struct Row: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        /// The short board code ("RUN"); the title stays out of small widgets and the lock screen.
        public var code: String?
        public var title: String?
        public var mark: Mark
    }

    public struct Friend: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var hue: Int?
        public var loggedToday: Bool
    }

    public enum Phase: String, Codable, Sendable {
        case lobby, active, ended
    }

    public var journeyId: String
    public var challengeName: String
    public var today: String
    public var phase: Phase
    public var startDate: String
    public var endDate: String
    public var livesTotal: Int?
    public var livesLost: Int?
    /// You're out of this challenge (no lives left).
    public var isOut: Bool
    public var myHue: Int?
    public var rows: [Row]
    public var friends: [Friend]
    public var fetchedAt: Date

    public var loggedCount: Int { rows.filter { $0.mark != .open }.count }
    public var livesLeft: Int? {
        guard let t = livesTotal else { return nil }
        return max(0, t - (livesLost ?? 0))
    }
    /// 1-based day of the challenge, nil before it starts.
    public var dayNumber: Int? {
        guard phase != .lobby, let n = Day.between(startDate, today) else { return nil }
        return min(n + 1, totalDays)
    }
    public var totalDays: Int { (Day.between(startDate, endDate) ?? 0) + 1 }
    public var daysUntilStart: Int? {
        guard phase == .lobby, let n = Day.between(today, startDate) else { return nil }
        return max(0, n)
    }
    public var friendsLoggedCount: Int { friends.filter(\.loggedToday).count }
}

public extension TodaySummary {
    /// Builds the summary from GET /api/board. Returns nil if the board has no row for you (shouldn't happen).
    init?(board: BoardResponse, now: Date = Date()) {
        guard let me = board.members.first(where: { $0.isYou == true }) else { return nil }
        let today = board.today
        let j = board.journey

        let phase: Phase
        switch j.status {
        case "lobby": phase = .lobby
        case "ended": phase = .ended
        default: phase = today < j.startDate ? .lobby : today > j.endDate ? .ended : .active
        }

        let active = (me.commitments ?? [])
            .filter { Self.isActive($0, on: today) }
            .sorted { ($0.order ?? 0) < ($1.order ?? 0) }
        let myCells = me.cells ?? [:]
        let rows = active.map { c in
            Row(id: c.id, code: c.code, title: c.text, mark: Self.mark(myCells[c.id]?[today]))
        }

        let friends = board.members
            .filter { $0.isYou != true && $0.standing?.state != "out" }
            .map { m in
                Friend(
                    id: m.userId,
                    name: m.displayName ?? "",
                    hue: m.hue?.degrees,
                    loggedToday: (m.cells ?? [:]).values.contains { $0[today] != nil && $0[today] != "autoFail" }
                )
            }

        self.init(
            journeyId: j.id,
            challengeName: j.name ?? "Bonflower",
            today: today,
            phase: phase,
            startDate: j.startDate,
            endDate: j.endDate,
            livesTotal: j.settings?.missedLimit,
            livesLost: me.standing?.livesLost ?? me.standing?.missedDays?.count,
            isOut: me.standing?.state == "out",
            myHue: me.hue?.degrees,
            rows: rows,
            friends: friends,
            fetchedAt: now
        )
    }

    /// A commitment counts on `day` once it exists and until it's removed (archivedDay is the first day it's gone).
    static func isActive(_ c: BoardResponse.Commitment, on day: String) -> Bool {
        if let created = c.createdDay, created > day { return false }
        if let gone = c.archivedDay, gone <= day { return false }
        if let removed = c.removedDay, removed <= day { return false }
        return true
    }

    static func mark(_ cell: String?) -> Mark {
        switch cell {
        case nil: return .open
        case "done": return .done
        case "skip": return .skip
        default: return .fail   // "fail" and the day-closing "autoFail"
        }
    }

    /// The same summary on the next day, before the network has said anything: nothing logged yet by anyone.
    /// Used for the widget's midnight entry so it never shows yesterday's checkmarks as today's.
    func rolledOver(to day: String) -> TodaySummary {
        var s = self
        guard day > today else { return s }
        s.today = day
        s.rows = rows.map { Row(id: $0.id, code: $0.code, title: $0.title, mark: .open) }
        s.friends = friends.map { Friend(id: $0.id, name: $0.name, hue: $0.hue, loggedToday: false) }
        if s.phase == .lobby, day >= startDate { s.phase = .active }
        if day > endDate { s.phase = .ended }
        return s
    }

    static let sample = TodaySummary(
        journeyId: "sample",
        challengeName: "December Challenge",
        today: "2026-12-12",
        phase: .active,
        startDate: "2026-12-01",
        endDate: "2026-12-31",
        livesTotal: 3,
        livesLost: 1,
        isOut: false,
        myHue: 30,
        rows: [
            Row(id: "a", code: "RUN", title: "Run", mark: .done),
            Row(id: "b", code: "RD", title: "Read", mark: .done),
            Row(id: "c", code: "NS", title: "No sugar", mark: .open),
        ],
        friends: [
            Friend(id: "1", name: "Sam", hue: 150, loggedToday: true),
            Friend(id: "2", name: "Ari", hue: 260, loggedToday: false),
            Friend(id: "3", name: "Jo", hue: 330, loggedToday: true),
            Friend(id: "4", name: "Lee", hue: 90, loggedToday: false),
        ],
        fetchedAt: Date(timeIntervalSince1970: 0)
    )
}
