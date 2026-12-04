import WidgetKit
import SwiftUI
import BonflowerKit

struct TodayView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch entry.result {
        case .summary(let s): SummaryView(s: s, family: family, stale: false)
        case .offline(let s?): SummaryView(s: s, family: family, stale: true)
        case .offline(nil): Message(family: family, title: "Can't reach Bonflower", detail: "Trying again soon.")
        case .signedOut: Message(family: family, title: "Open Bonflower", detail: "Sign in to see today here.")
        case .noChallenge: Message(family: family, title: "No challenge yet", detail: "Join one in Bonflower.")
        }
    }
}

// MARK: - The summary, per size

private struct SummaryView: View {
    let s: TodaySummary
    let family: WidgetFamily
    let stale: Bool

    var mine: Color { .player(s.myHue) }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text(inlineText)
        case .systemMedium: medium
        default: small
        }
    }

    // Small: name, "2 of 3", one mark per commitment, then day and lives.
    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.challengeName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Palette.text2)
                .lineLimit(1)
            Spacer(minLength: 0)
            headline
            Marks(rows: s.rows, color: mine)
            Spacer(minLength: 0)
            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // Medium: the small layout, plus friends' colors (filled = logged today).
    private var medium: some View {
        HStack(alignment: .top, spacing: 16) {
            small
            VStack(alignment: .leading, spacing: 8) {
                Text(s.friends.isEmpty ? " " : "Friends today")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.text2)
                Friends(friends: s.friends)
                Spacer(minLength: 0)
                if !s.friends.isEmpty {
                    Text("\(s.friendsLoggedCount) of \(s.friends.count) logged")
                        .font(.caption2)
                        .foregroundStyle(Palette.text3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var headline: some View {
        switch s.phase {
        case .lobby:
            Text(s.daysUntilStart == 1 ? "Starts tomorrow" : "Starts in \(s.daysUntilStart ?? 0) days")
                .font(.headline).foregroundStyle(Palette.text)
        case .ended:
            Text("Finished").font(.headline).foregroundStyle(Palette.text)
        case .active:
            if s.isOut {
                Text("Out of lives").font(.headline).foregroundStyle(Palette.text)
            } else if s.rows.isEmpty {
                Text("No commitments").font(.headline).foregroundStyle(Palette.text)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(s.loggedCount)").font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(Palette.text)
                    Text("of \(s.rows.count) today").font(.subheadline).foregroundStyle(Palette.text2)
                }
                .contentTransition(.numericText())
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if let d = s.dayNumber { Text("Day \(d) of \(s.totalDays)") }
            if let left = s.livesLeft, let total = s.livesTotal, s.phase != .lobby {
                Lives(left: left, total: total, color: mine)
            }
            if stale { Image(systemName: "wifi.slash").imageScale(.small) }
        }
        .font(.caption2)
        .foregroundStyle(Palette.text3)
        .lineLimit(1)
    }

    // Lock screen
    private var circular: some View {
        Gauge(value: Double(s.loggedCount), in: 0...Double(max(1, s.rows.count))) {
            Text("Today")
        } currentValueLabel: {
            Text("\(s.loggedCount)/\(s.rows.count)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s.challengeName).font(.headline).lineLimit(1)
            Text(s.phase == .active ? "\(s.loggedCount) of \(s.rows.count) logged today" : (s.phase == .lobby ? "Starts in \(s.daysUntilStart ?? 0) days" : "Finished"))
            if let d = s.dayNumber, let left = s.livesLeft {
                Text("Day \(d) · \(left) \(left == 1 ? "life" : "lives") left").foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inlineText: String {
        s.phase == .active ? "\(s.loggedCount) of \(s.rows.count) today · \(s.challengeName)" : s.challengeName
    }
}

// MARK: - Pieces

/// One mark per commitment: filled = done, slashed = skip, × = didn't happen, ring = not logged yet.
private struct Marks: View {
    let rows: [TodaySummary.Row]
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            ForEach(rows.prefix(6)) { r in
                ZStack {
                    switch r.mark {
                    case .done:
                        Circle().fill(color)
                        Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundStyle(Palette.bg)
                    case .skip:
                        Circle().strokeBorder(color, lineWidth: 1.5)
                        Image(systemName: "minus").font(.system(size: 8, weight: .heavy)).foregroundStyle(color)
                    case .fail:
                        Circle().strokeBorder(Palette.text3, lineWidth: 1.5)
                        Image(systemName: "xmark").font(.system(size: 7, weight: .heavy)).foregroundStyle(Palette.text3)
                    case .open:
                        Circle().strokeBorder(Palette.soft, lineWidth: 2)
                    }
                }
                .frame(width: 16, height: 16)
                .accessibilityLabel("\(r.code ?? "Commitment"): \(r.mark.rawValue)")
            }
        }
    }
}

private struct Lives: View {
    let left: Int
    let total: Int
    let color: Color

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<min(total, 5), id: \.self) { i in
                Image(systemName: i < left ? "heart.fill" : "heart")
                    .foregroundStyle(i < left ? color : Palette.text3)
            }
        }
        .imageScale(.small)
        .accessibilityLabel("\(left) of \(total) lives left")
    }
}

private struct Friends: View {
    let friends: [TodaySummary.Friend]

    var body: some View {
        let shown = Array(friends.prefix(8))
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 6), count: 4), alignment: .leading, spacing: 6) {
            ForEach(shown) { f in
                let c = Color.player(f.hue)
                ZStack {
                    if f.loggedToday { Circle().fill(c) } else { Circle().strokeBorder(c.opacity(0.6), lineWidth: 1.5) }
                    Text(String(f.name.prefix(1)).uppercased())
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(f.loggedToday ? Palette.bg : c)
                }
                .frame(width: 24, height: 24)
                .accessibilityLabel("\(f.name): \(f.loggedToday ? "logged today" : "not yet")")
            }
        }
    }
}

private struct Message: View {
    let family: WidgetFamily
    let title: String
    let detail: String

    var body: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "leaf")
        case .accessoryInline:
            Text(title)
        case .accessoryRectangular:
            VStack(alignment: .leading) { Text(title).font(.headline); Text(detail).foregroundStyle(.secondary) }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text("Bonflower").font(.caption.weight(.semibold)).foregroundStyle(Palette.text2)
                Spacer(minLength: 0)
                Text(title).font(.headline).foregroundStyle(Palette.text)
                Text(detail).font(.caption).foregroundStyle(Palette.text3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

#Preview(as: .systemSmall) { TodayWidget() } timeline: { Entry(date: .now, result: .summary(.sample)) }
#Preview(as: .systemMedium) { TodayWidget() } timeline: { Entry(date: .now, result: .summary(.sample)) }
