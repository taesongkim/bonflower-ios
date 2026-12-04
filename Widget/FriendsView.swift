import WidgetKit
import SwiftUI
import BonflowerKit

struct FriendsView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch entry.result {
        case .summary(let s): FriendsBoard(s: s, family: family, style: entry.style, stale: false, ui: entry.ui)
        case .offline(let s?): FriendsBoard(s: s, family: family, style: entry.style, stale: true, ui: entry.ui)
        default: messageFor(entry.result, family: family)
        }
    }
}

/// The Friends widget (design canvas "Bonflower widgets v3"). Medium: the four who checked in most recently, then +N,
/// everyone at full strength.
/// Large: the whole group as a grid of faces with segments as rings or bars (Edit Widget), or a list of five.
/// Everyone who isn't done for the day sits dim; finished people light up with a soft glow.
struct FriendsBoard: View {
    let s: TodaySummary
    let family: WidgetFamily
    let style: FriendsStyle
    let stale: Bool
    let ui: WidgetUI

    var body: some View {
        if s.friends.isEmpty && !(family == .systemLarge && style != .list) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Friends").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.text)
                Spacer(minLength: 0)
                Text("No one else here yet").font(.headline).foregroundStyle(Palette.text2)
                Text("Invite friends from Bonflower.").font(.caption).foregroundStyle(Palette.text3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(16)
        } else if family == .systemLarge {
            switch style {
            case .list: list.padding(16)
            case .bars, .rings: WholeGroup(s: s, rings: style == .rings, stale: stale, yesterday: ui.friendsShowYesterday && s.hasYesterday)
                .padding(16)
            }
        } else {
            medium.padding(.vertical, 14).padding(.horizontal, 12)
        }
    }

    private var doneText: String { "\(s.friendsDoneCount) of \(s.friends.count) done" }

    private var offlineMark: some View {
        Image(systemName: "wifi.slash").font(.system(size: 10)).foregroundStyle(Palette.text3)
    }

    // MARK: Medium

    /// Medium orders people by their last check-in, not their last visit (Justin, Dec 4). Servers from before the
    /// board sent lastCheckIn fall back to last active.
    private var byCheckIn: Bool { s.friends.contains { $0.lastCheckIn != nil } }
    private func lastAction(_ f: TodaySummary.Friend) -> Date? { byCheckIn ? f.lastCheckIn : f.lastActive }

    private var medium: some View {
        let ordered = s.friends.sorted { (lastAction($0) ?? .distantPast) > (lastAction($1) ?? .distantPast) }
        let shown = Array(ordered.prefix(s.friends.count > 5 ? 4 : 5))
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Text("Friends").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.text)
                Spacer(minLength: 0)
                if stale { offlineMark }
                Text("\(doneText) today").font(.system(size: 12)).foregroundStyle(Palette.text3)
            }
            .frame(height: 18)
            .padding(.horizontal, 4)
            HStack(alignment: .top, spacing: 2) {
                ForEach(shown) { f in column(f, most: shown.map(\.cells.count).max() ?? 1) }
                if s.friends.count > shown.count {
                    VStack(spacing: 6) {
                        Text("+\(s.friends.count - shown.count)")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.text2)
                            .frame(width: 40, height: 40)
                            .background(Palette.soft, in: Circle())
                        Text("more").font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.text2)
                    }
                    .frame(maxWidth: .infinity)
                }
                ForEach(0..<max(0, 5 - shown.count - (s.friends.count > shown.count ? 1 : 0)), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// `most`: the most rows anyone shown has; everyone's cells take the size that fits it (Justin, Dec 4).
    private func column(_ f: TodaySummary.Friend, most: Int) -> some View {
        let colors = CellColors(hue: f.hue)
        let n = max(1, most)
        let cell = min(12, (60 - 2 * CGFloat(n - 1)) / CGFloat(n))
        return VStack(spacing: 0) {
            Face(f, size: 40)
            Text(f.name).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.text).lineLimit(1)
                .padding(.top, 6)
            HStack(spacing: 2) {
                ForEach(f.cells) { c in LiveCell(mark: c.mark, colors: colors, size: cell, glyphWeight: 3, key: c.id + s.today) }
            }
            .frame(height: 12)
            .padding(.top, 4)
            Text(shortAgo(lastAction(f))).font(.system(size: 11)).foregroundStyle(Palette.text3).lineLimit(1)
                .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel("\(f.name), \(f.isDone() ? "done for today" : "\(f.cells.filter { $0.mark != .open }.count) of \(f.cells.count) logged")")
    }

    // MARK: Large, list

    private var list: some View {
        let top = Array(s.friends.prefix(5))
        let rest = Array(s.friends.dropFirst(5))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("Friends").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.text)
                Text("Today").font(.system(size: 13)).foregroundStyle(Palette.text3)
                Spacer(minLength: 0)
                if stale { offlineMark }
                Text(doneText).font(.system(size: 12)).foregroundStyle(Palette.text3)
            }
            .frame(height: 20)
            VStack(spacing: 0) {
                ForEach(Array(top.enumerated()), id: \.element.id) { i, f in
                    VStack(spacing: 0) {
                        if i > 0 { Rectangle().fill(Palette.text.opacity(0.08)).frame(height: 1) }
                        ListRow(f: f, today: s.today, most: top.map(\.cells.count).max() ?? 0).frame(height: i > 0 ? 49 : 50)
                    }
                }
            }
            .padding(.top, 8)
            Spacer(minLength: 0)
            if !rest.isEmpty {
                HStack(spacing: 8) {
                    HStack(spacing: -6) {
                        ForEach(rest.prefix(4)) { f in
                            Face(f, size: 20).overlay(Circle().strokeBorder(Palette.bg, lineWidth: 2).padding(-2))
                        }
                    }
                    Text("+\(rest.count) more").font(.system(size: 12)).foregroundStyle(Palette.text3).padding(.leading, 6)
                }
                .frame(height: 22)
            }
        }
    }
}

/// One friend in the large list: face, name and how long ago, then their cells with each row's icon above. Everyone
/// at full strength here (Justin, Dec 4).
struct ListRow: View {
    let f: TodaySummary.Friend
    var today: String = ""
    /// The most rows anyone in the list has: everyone's cells share the size that fits it.
    var most: Int = 0

    var body: some View {
        let colors = CellColors(hue: f.hue)
        let size: CGFloat = max(most, f.cells.count) > 5 ? 14 : 18
        HStack(spacing: 11) {
            Face(f, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.name).font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.text).lineLimit(1)
                Text(agoText(f.lastActive)).font(.system(size: 12)).foregroundStyle(Palette.text3).lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: max(most, f.cells.count) > 5 ? 4 : 6) {
                ForEach(f.cells.prefix(8)) { c in
                    VStack(spacing: 4) {
                        CommitmentTag(icon: c.icon, code: c.code, color: colors.fill, size: 11)
                            .opacity(c.icon == nil && c.code == nil ? 0 : 1)
                        LiveCell(mark: c.mark, colors: colors, size: size, key: c.id + today)
                    }
                }
            }
        }
    }
}

/// Everyone in the challenge, you first, six to a row. Under each face (bars) or around it (rings), one segment per
/// commitment fills left to right as they log. Yesterday / Today tabs switch the day.
struct WholeGroup: View {
    let s: TodaySummary
    let rings: Bool
    let stale: Bool
    let yesterday: Bool

    var people: [TodaySummary.Friend] { Array(s.everyone.prefix(30)) }

    var body: some View {
        let all = people
        let lines: [[TodaySummary.Friend]] = stride(from: 0, to: all.count, by: 6).map { (i: Int) -> [TodaySummary.Friend] in
            Array(all[i..<min(i + 6, all.count)])
        }
        let done = all.filter { $0.isDone(yesterday: yesterday) }.count
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(s.challengeName).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.text).lineLimit(1)
                Spacer(minLength: 0)
                if stale { Image(systemName: "wifi.slash").font(.system(size: 10)).foregroundStyle(Palette.text3) }
                if s.hasYesterday { tab("Yesterday", on: yesterday, yesterday: true) }
                tab("Today", on: !yesterday, yesterday: false)
            }
            .frame(height: 20)
            VStack(spacing: rings ? 12 : 11) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    HStack(spacing: 0) {
                        ForEach(line) { p in person(p).frame(maxWidth: .infinity) }
                        ForEach(0..<(6 - line.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                    }
                }
            }
            .padding(.top, 14)
            Spacer(minLength: 0)
            Text("\(done) of \(all.count) done")
                .font(.system(size: 11)).foregroundStyle(Palette.text3)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    func tab(_ title: String, on: Bool, yesterday: Bool) -> some View {
        Button(intent: ShowDayIntent(widget: "friends", yesterday: yesterday)) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(on ? Palette.text : Palette.text3)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder func person(_ p: TodaySummary.Friend) -> some View {
        let marks = p.marks(yesterday: yesterday)
        let color = Color.player(p.hue)
        let done = p.isDone(yesterday: yesterday)
        Group {
            if rings {
                ZStack {
                    SegmentRing(marks: marks, color: color, diameter: 40)
                    Face(p, size: 32)
                }
                .frame(width: 44, height: 44)
            } else {
                VStack(spacing: 5) {
                    Face(p, size: 34)
                    SegmentBar(marks: marks, color: color, width: 30)
                }
            }
        }
        .opacity(done ? 1 : GroupLook.dim)
        .accessibilityElement()
        .accessibilityLabel("\(p.name), \(done ? "done" : "\(marks.filter { $0 != .open }.count) of \(marks.count) logged")")
    }
}
