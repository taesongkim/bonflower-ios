import Foundation

/// Calendar days as the server writes them ("2026-12-04"). Day math is done in UTC so it never shifts with the
/// phone's time zone: the server already decided which day "today" is for this person.
public enum Day {
    private static var utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    public static func date(_ day: String) -> Date? {
        let p = day.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return utc.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    public static func string(_ date: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Whole days from a to b (b − a).
    public static func between(_ a: String, _ b: String) -> Int? {
        guard let da = date(a), let db = date(b) else { return nil }
        return utc.dateComponents([.day], from: da, to: db).day
    }

    public static func adding(_ n: Int, to day: String) -> String? {
        guard let d = date(day), let r = utc.date(byAdding: .day, value: n, to: d) else { return nil }
        return string(r)
    }

    /// The phone's own calendar day, for the offline midnight rollover.
    public static func local(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
