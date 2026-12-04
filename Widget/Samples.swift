import Foundation
import BonflowerKit

/// Made-up boards for the widget gallery and the snapshot tests: a full group of 30, and you with 3, 5 or 8
/// commitments. Nobody real.
enum Samples {
    static let titles: [(String, String, String)] = [
        ("shoe", "RUN", "Run 3 miles"), ("book", "RD", "Read 20 pages"), ("candy", "NS", "No sugar"),
        ("cup", "H2O", "Drink 2L of water"), ("bed", "BED", "In bed by 11"), ("gym", "GYM", "Lift weights"),
        ("phone", "PH", "No phone after 10"), ("dinner", "CK", "Cook dinner"),
    ]

    static let names = ["Sam", "Kai", "Jo", "Lee", "Mina", "Rae", "Theo", "Nia", "Ben", "Ivy", "Omar", "Zoe", "Max", "Lena",
                        "Ravi", "Tess", "Leo", "Maya", "Finn", "Ana", "Jude", "Cleo", "Eli", "Rosa", "Hugo", "Ada", "Nico", "Bea", "Ari"]

    /// The canvas's pattern: everyone's marks cycle through done, done, skip, done, fail, open; every 7th person
    /// hasn't started.
    static func marks(_ i: Int, _ n: Int) -> [TodaySummary.Mark] {
        let cycle: [TodaySummary.Mark] = [.done, .done, .skip, .done, .fail, .open]
        return (0..<n).map { k in i % 7 == 6 ? .open : cycle[(i + k) % 6] }
    }

    /// You with `count` commitments and these marks for today (yesterday: one left open).
    static func me(_ count: Int, today: [TodaySummary.Mark]) -> TodaySummary {
        var s = group
        s.rows = (0..<count).map { (i: Int) -> TodaySummary.Row in
            let t = titles[i % titles.count]
            return TodaySummary.Row(id: "r\(i)", code: t.1, title: t.2, icon: t.0, lockIn: i == 2,
                                    mark: i < today.count ? today[i] : .open, yesterday: i == 1 ? .open : .done)
        }
        s.me?.cells = s.rows.map { TodaySummary.FriendCell(id: $0.id, icon: $0.icon, code: $0.code, mark: $0.mark, yesterday: $0.yesterday) }
        return s
    }

    static let group: TodaySummary = {
        var s = TodaySummary.sample
        let counts = [3, 3, 2, 5, 2]
        let now = Date()
        s.friends = Samples.names.enumerated().map { (j, name) -> TodaySummary.Friend in
            let i = j + 1
            let ms = Samples.marks(i, counts[i % counts.count])
            let cells = ms.enumerated().map { (k, m) -> TodaySummary.FriendCell in
                TodaySummary.FriendCell(id: "\(name)\(k)", icon: k == 1 ? nil : Samples.titles[(i + k) % Samples.titles.count].0, code: nil,
                                        mark: m, yesterday: k == 0 && i % 4 == 0 ? .open : .done)
            }
            return TodaySummary.Friend(id: "f\(i)", name: name, hue: (i * 47 + 150) % 360, loggedToday: ms.contains { $0 != .open },
                                       lastActive: now.addingTimeInterval(-Double([1, 10, 25, 60, 120, 300, 1440, 2000][min(j, 7)] * 60 + j)),
                                       cells: cells)
        }
        return s
    }()
}
