import Foundation

/// Everything the widgets draw: your rows for yesterday and today, the day count, lives, and your friends' latest
/// activity with their cells for today. Codable so the last good one can be cached for when there's no network.
public struct TodaySummary: Codable, Equatable, Sendable {
    /// A cell, as the board draws it (grid.js cellHtml / board.css .cell).
    public enum Mark: String, Codable, Sendable {
        /// Filled in your color with a check.
        case done
        /// Filled in your color, no glyph.
        case skip
        /// Half-tinted with an × (also the day-closing auto-fail).
        case fail
        /// Nothing logged.
        case open
    }

    public struct Row: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        /// The board code ("RUN"), drawn when there's no icon.
        public var code: String?
        public var title: String?
        /// A commitment icon id (Widget/Icons.xcassets "ic-<id>"), or nil for letters.
        public var icon: String?
        /// Level 2: a logged Fail costs a life and needs the app's confirm, so the widget never offers one.
        public var lockIn: Bool
        public var mark: Mark
        public var yesterday: Mark?

        public init(id: String, code: String?, title: String?, icon: String?, lockIn: Bool = false, mark: Mark, yesterday: Mark? = nil) {
            self.id = id; self.code = code; self.title = title; self.icon = icon; self.lockIn = lockIn; self.mark = mark; self.yesterday = yesterday
        }
    }

    public struct FriendCell: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        /// Nil on a private row (the board never says what it is).
        public var icon: String?
        public var code: String?
        public var mark: Mark
        /// Yesterday's mark, nil when the row didn't exist yet (the whole-group widget's Yesterday tab).
        public var yesterday: Mark?

        public init(id: String, icon: String?, code: String?, mark: Mark, yesterday: Mark? = nil) {
            self.id = id; self.icon = icon; self.code = code; self.mark = mark; self.yesterday = yesterday
        }
    }

    public struct Friend: Codable, Equatable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var hue: Int?
        public var loggedToday: Bool
        public var lastActive: Date?
        /// Their last check-in you can see (the board's lastCheckIn; servers before Dec 4 don't send it).
        public var lastCheckIn: Date? = nil
        public var cells: [FriendCell]
        /// Their drawing (png / jpeg / webp bytes). Not cached: the cache stays small.
        public var avatar: Data?

        enum CodingKeys: String, CodingKey { case id, name, hue, loggedToday, lastActive, lastCheckIn, cells }

        public init(id: String, name: String, hue: Int?, loggedToday: Bool, lastActive: Date? = nil, lastCheckIn: Date? = nil,
                    cells: [FriendCell] = [], avatar: Data? = nil) {
            self.id = id; self.name = name; self.hue = hue; self.loggedToday = loggedToday; self.lastActive = lastActive
            self.lastCheckIn = lastCheckIn; self.cells = cells; self.avatar = avatar
        }

        /// Their marks for one day: today's, or yesterday's (rows that existed then).
        public func marks(yesterday: Bool) -> [Mark] {
            yesterday ? cells.compactMap(\.yesterday) : cells.map(\.mark)
        }

        /// Every row logged for the day (what lights a face up on the widgets).
        public func isDone(yesterday: Bool = false) -> Bool {
            let m = marks(yesterday: yesterday)
            return !m.isEmpty && !m.contains(.open)
        }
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
    /// You, drawn like a friend (your face and your cells) for the whole-group widget.
    public var me: Friend? = nil
    public var fetchedAt: Date
    /// Days you can still log, from the server (today, and yesterday while its window is open).
    public var openDays: [String]

    public var yesterday: String { Day.adding(-1, to: today) ?? today }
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
    /// Friends with every row logged today.
    public var friendsDoneCount: Int { friends.filter { $0.isDone() }.count }
    /// You first, then everyone else (the whole-group widget).
    public var everyone: [Friend] { (me.map { [$0] } ?? []) + friends }
    /// Whether a cell on `day` can be logged from the widget.
    public func canLog(_ day: String) -> Bool {
        phase == .active && !isOut && day >= startDate && openDays.contains(day)
    }
    /// Whether yesterday is a challenge day at all (day 1 has none).
    public var hasYesterday: Bool { phase != .lobby && yesterday >= startDate }
}

public extension TodaySummary {
    /// Builds the summary from GET /api/board. Returns nil if the board has no row for you (shouldn't happen).
    init?(board: BoardResponse, now: Date = Date()) {
        guard let me = board.members.first(where: { $0.isYou == true }) else { return nil }
        let today = board.today
        let yesterday = Day.adding(-1, to: today) ?? today
        let j = board.journey
        let settings = j.settings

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
            Row(id: c.id, code: c.code, title: c.text, icon: c.icon,
                lockIn: Self.isLockIn(c, settings),
                mark: Self.mark(myCells[c.id]?[today]),
                yesterday: Self.isActive(c, on: yesterday) ? Self.mark(myCells[c.id]?[yesterday]) : nil)
        }

        func person(_ m: BoardResponse.Member) -> Friend {
            let cells = (m.commitments ?? [])
                .filter { Self.isActive($0, on: today) }
                .sorted { ($0.order ?? 0) < ($1.order ?? 0) }
                .map { c in FriendCell(id: c.id, icon: c.icon, code: c.code, mark: Self.mark(m.cells?[c.id]?[today]),
                                       yesterday: Self.isActive(c, on: yesterday) && yesterday >= j.startDate ? Self.mark(m.cells?[c.id]?[yesterday]) : nil) }
            return Friend(
                id: m.userId,
                name: m.displayName ?? "",
                hue: m.hue?.degrees,
                loggedToday: (m.cells ?? [:]).values.contains { $0[today] != nil && $0[today] != "autoFail" },
                lastActive: m.lastActive.map { Date(timeIntervalSince1970: $0 / 1000) },
                lastCheckIn: m.lastCheckIn.map { Date(timeIntervalSince1970: $0 / 1000) },
                cells: cells,
                avatar: Self.imageData(fromDataURL: m.avatar)
            )
        }
        let friends = board.members
            .filter { $0.isYou != true && $0.standing?.state != "out" }
            .map(person)
            .sorted { ($0.lastActive ?? .distantPast) > ($1.lastActive ?? .distantPast) }
        var meFace = person(me)
        meFace.name = "You"

        self.init(
            journeyId: j.id,
            challengeName: j.name ?? "Bonflower",
            today: today,
            phase: phase,
            startDate: j.startDate,
            endDate: j.endDate,
            livesTotal: settings?.missedLimit,
            livesLost: me.standing?.livesLost ?? me.standing?.missedDays?.count,
            isOut: me.standing?.state == "out",
            myHue: me.hue?.degrees,
            rows: rows,
            friends: friends,
            me: meFace,
            fetchedAt: now,
            openDays: me.standing?.openDays ?? [today]
        )
    }

    /// A commitment counts on `day` once it exists and until it's removed (archivedDay is the first day it's gone).
    static func isActive(_ c: BoardResponse.Commitment, on day: String) -> Bool {
        if let created = c.createdDay, created > day { return false }
        if let gone = c.archivedDay, gone <= day { return false }
        if let removed = c.removedDay, removed <= day { return false }
        return true
    }

    /// grid.js levelOf: a commitment's own level where members pick, else the host's.
    static func isLockIn(_ c: BoardResponse.Commitment, _ s: BoardResponse.Settings?) -> Bool {
        if s?.memberPicksLevel == true { return c.level == "lockIn" }
        return s?.baseLevel == "lockIn" || c.level == "lockIn"
    }

    static func mark(_ cell: String?) -> Mark {
        switch cell {
        case nil: return .open
        case "done": return .done
        case "skip": return .skip
        default: return .fail   // "fail" and the day-closing "autoFail"
        }
    }

    /// Raster avatars only (an svg+xml drawing can't be shown in a widget; the initial stands in).
    static func imageData(fromDataURL s: String?) -> Data? {
        guard let s, s.hasPrefix("data:image/"), !s.hasPrefix("data:image/svg"),
              let comma = s.firstIndex(of: ","), s[..<comma].hasSuffix(";base64") else { return nil }
        return Data(base64Encoded: String(s[s.index(after: comma)...]))
    }

    /// The same summary with one cell changed (the widget's tap shows at once, before the server answers).
    func setting(_ status: String, commitment id: String, on day: String) -> TodaySummary {
        var s = self
        let m: Mark = status == "clear" ? .open : Self.mark(status)
        s.rows = rows.map { r in
            guard r.id == id else { return r }
            var r = r
            if day == today { r.mark = m } else if day == yesterday { r.yesterday = m }
            return r
        }
        s.me?.cells = (me?.cells ?? []).map { c in
            guard c.id == id else { return c }
            var c = c
            if day == today { c.mark = m } else if day == yesterday, c.yesterday != nil { c.yesterday = m }
            return c
        }
        if let me = s.me { s.me?.loggedToday = me.cells.contains { $0.mark != .open } }
        return s
    }

    /// The same summary on the next day, before the network has said anything: nothing logged yet by anyone.
    /// Used for the widget's midnight entry so it never shows yesterday's checkmarks as today's.
    func rolledOver(to day: String) -> TodaySummary {
        var s = self
        guard day > today else { return s }
        let wasToday = today
        s.today = day
        s.rows = rows.map { r in
            var r = r
            r.yesterday = (Day.adding(1, to: wasToday) == day) ? r.mark : nil
            r.mark = .open
            return r
        }
        let nextDay = Day.adding(1, to: wasToday) == day
        func roll(_ f: Friend) -> Friend {
            var f = f
            f.loggedToday = false
            f.cells = f.cells.map { var c = $0; c.yesterday = nextDay ? c.mark : nil; c.mark = .open; return c }
            return f
        }
        s.friends = friends.map(roll)
        s.me = me.map(roll)
        s.openDays = openDays.filter { $0 >= wasToday } + [day]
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
            Row(id: "a", code: "RUN", title: "Run 3 miles", icon: "shoe", mark: .done, yesterday: .done),
            Row(id: "b", code: "RD", title: "Read 20 pages", icon: "book", mark: .skip, yesterday: .fail),
            Row(id: "c", code: "NS", title: "No sugar", icon: "candy", mark: .open, yesterday: .done),
        ],
        friends: [
            Friend(id: "1", name: "Sam", hue: 150, loggedToday: true, lastActive: Date().addingTimeInterval(-600),
                   cells: [FriendCell(id: "s1", icon: "glass", code: "WA", mark: .done), FriendCell(id: "s2", icon: nil, code: nil, mark: .done)]),
            Friend(id: "2", name: "Ari", hue: 260, loggedToday: false, lastActive: Date().addingTimeInterval(-7200),
                   cells: [FriendCell(id: "a1", icon: "dinner", code: "DN", mark: .open)]),
            Friend(id: "3", name: "Jo", hue: 330, loggedToday: true, lastActive: Date().addingTimeInterval(-86000),
                   cells: [FriendCell(id: "j1", icon: "phone", code: "PH", mark: .fail), FriendCell(id: "j2", icon: "bed", code: "BD", mark: .skip)]),
        ],
        me: Friend(id: "me", name: "You", hue: 30, loggedToday: true,
                   cells: [FriendCell(id: "a", icon: "shoe", code: "RUN", mark: .done, yesterday: .done),
                           FriendCell(id: "b", icon: "book", code: "RD", mark: .skip, yesterday: .fail),
                           FriendCell(id: "c", icon: "candy", code: "NS", mark: .open, yesterday: .done)]),
        fetchedAt: Date(timeIntervalSince1970: 0),
        openDays: ["2026-12-11", "2026-12-12"]
    )
}
