import WidgetKit
import SwiftUI
import BonflowerKit

struct FriendsView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch entry.result {
        case .summary(let s): FriendsList(s: s, family: family, stale: false)
        case .offline(let s?): FriendsList(s: s, family: family, stale: true)
        default: messageFor(entry.result, family: family)
        }
    }
}

struct FriendsList: View {
    let s: TodaySummary
    let family: WidgetFamily
    let stale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: family == .systemLarge ? 9 : 6) {
            HStack(spacing: 6) {
                Text("Friends").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text)
                Text(s.challengeName).font(.caption).foregroundStyle(Palette.text3).lineLimit(1)
                Spacer(minLength: 0)
                if stale { Image(systemName: "wifi.slash").font(.caption2).foregroundStyle(Palette.text3) }
                if !s.friends.isEmpty {
                    Text("\(s.friendsLoggedCount)/\(s.friends.count) today").font(.caption2).foregroundStyle(Palette.text3)
                }
            }
            if s.friends.isEmpty {
                Spacer(minLength: 0)
                Text("No one else here yet").font(.headline).foregroundStyle(Palette.text2)
                Spacer(minLength: 0)
            } else {
                ForEach(s.friends.prefix(family == .systemLarge ? 7 : 3)) { f in FriendRow(f: f, today: s.today) }
                Spacer(minLength: 0)
            }
        }
    }
}

/// One friend: their face, name and when they were last active, then their cells for today (with each row's icon
/// above it; a private row shows just the cell, as on the board).
struct FriendRow: View {
    let f: TodaySummary.Friend
    let today: String

    /// "Active now", "12m ago", "3h ago", "2d ago".
    static func ago(_ at: Date, now: Date) -> String {
        let m = Int(now.timeIntervalSince(at) / 60)
        if m < 2 { return "Active now" }
        if m < 60 { return "\(m)m ago" }
        if m < 60 * 24 { return "\(m / 60)h ago" }
        return "\(m / (60 * 24))d ago"
    }

    var body: some View {
        let colors = CellColors(hue: f.hue)
        HStack(spacing: 8) {
            Face(name: f.name, hue: f.hue, avatar: f.avatar, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).font(.caption.weight(.semibold)).foregroundStyle(Palette.text).lineLimit(1)
                Group {
                    if let at = f.lastActive {
                        Text(Self.ago(at, now: Date()))
                    } else {
                        Text("No activity yet")
                    }
                }
                .font(.caption2).foregroundStyle(Palette.text3).lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                ForEach(f.cells.prefix(4)) { c in
                    VStack(spacing: 2) {
                        CommitmentTag(icon: c.icon, code: c.code, color: colors.fill, size: 10)
                            .opacity(c.icon == nil && c.code == nil ? 0 : 1)
                        CellView(mark: c.mark, colors: colors, size: 18, open: true)
                    }
                }
            }
        }
    }
}
