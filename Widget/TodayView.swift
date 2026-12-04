import WidgetKit
import SwiftUI
import BonflowerKit

struct TodayView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch entry.result {
        case .summary(let s): TodayBoard(s: s, family: family, stale: false, selection: entry.selection)
        case .offline(let s?): TodayBoard(s: s, family: family, stale: true, selection: entry.selection)
        default: messageFor(entry.result, family: family)
        }
    }
}

struct TodayBoard: View {
    let s: TodaySummary
    let family: WidgetFamily
    let stale: Bool
    let selection: CellSelection?

    var colors: CellColors { CellColors(hue: s.myHue) }
    var mine: Color { .player(s.myHue) }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text(inlineText)
        case .systemSmall: small
        case .systemLarge: large
        default: medium
        }
    }

    // MARK: Home Screen

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Text(s.challengeName).font(.caption2.weight(.semibold)).foregroundStyle(Palette.text2).lineLimit(1)
                Spacer(minLength: 0)
                if stale { Image(systemName: "wifi.slash").font(.caption2).foregroundStyle(Palette.text3) }
                lives.font(.system(size: 8))
            }
            Spacer(minLength: 0)
            if let note = phaseNote {
                Text(note).font(.headline).foregroundStyle(Palette.text)
            } else if let pick = chosenRow {
                ChoicePanel(s: s, row: pick.0, day: pick.1.day, colors: colors)
            } else {
                MyGrid(s: s, rows: Array(s.rows.prefix(3)), cell: 24, titles: false, selection: nil)
            }
            Spacer(minLength: 0)
        }
    }

    /// The row whose choices are open (small widgets show them as a panel instead of the grid).
    private var chosenRow: (TodaySummary.Row, CellSelection)? {
        guard let sel = selection, sel.journeyId == s.journeyId, s.canLog(sel.day),
              let r = s.rows.first(where: { $0.id == sel.commitmentId }),
              ((sel.day == s.today ? r.mark : r.yesterday) ?? .open) == .open else { return nil }
        return (r, sel)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if let note = phaseNote {
                Spacer(minLength: 0)
                Text(note).font(.title3.weight(.semibold)).foregroundStyle(Palette.text)
                Spacer(minLength: 0)
            } else {
                MyGrid(s: s, rows: Array(s.rows.prefix(3)), cell: 26, titles: true, selection: selection)
                Spacer(minLength: 0)
            }
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if let note = phaseNote {
                Text(note).font(.title3.weight(.semibold)).foregroundStyle(Palette.text).padding(.vertical, 8)
            } else {
                MyGrid(s: s, rows: Array(s.rows.prefix(5)), cell: 30, titles: true, selection: selection)
            }
            if !s.friends.isEmpty {
                Rectangle().fill(Palette.soft).frame(height: 1).padding(.vertical, 2)
                Text("Friends").font(.caption.weight(.semibold)).foregroundStyle(Palette.text2)
                ForEach(s.friends.prefix(4)) { f in FriendRow(f: f, today: s.today) }
            }
            Spacer(minLength: 0)
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(s.challengeName).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.text).lineLimit(1)
            if let d = s.dayNumber {
                Text("Day \(d) of \(s.totalDays)").font(.caption).foregroundStyle(Palette.text3).lineLimit(1)
            }
            Spacer(minLength: 0)
            if stale { Image(systemName: "wifi.slash").font(.caption2).foregroundStyle(Palette.text3) }
            lives.font(.caption2)
        }
    }

    @ViewBuilder private var lives: some View {
        if let left = s.livesLeft, let total = s.livesTotal, s.phase != .lobby {
            HStack(spacing: 1) {
                ForEach(0..<min(total, 5), id: \.self) { i in
                    Image(systemName: i < left ? "heart.fill" : "heart")
                        .foregroundStyle(i < left ? mine : Palette.text3)
                }
            }
            .imageScale(.small)
            .accessibilityElement()
            .accessibilityLabel("\(left) of \(total) lives left")
        }
    }

    /// Text in place of the grid before the start, after the end, when you're out, or with no commitments.
    private var phaseNote: String? {
        switch s.phase {
        case .lobby: return s.daysUntilStart == 1 ? "Starts tomorrow" : "Starts in \(s.daysUntilStart ?? 0) days"
        case .ended: return "Finished"
        case .active: return s.isOut ? "Out of lives" : s.rows.isEmpty ? "No commitments yet" : nil
        }
    }

    // MARK: Lock Screen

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
            Text(s.phase == .active ? "\(s.loggedCount) of \(s.rows.count) logged today" : (phaseNote ?? ""))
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

/// Your rows as a slice of the board: the icon tag (and title on wider widgets), then yesterday's and today's cells.
/// An empty cell you can still log is a button that shows that row's choices in place: the real done, skip and
/// didn't-happen cells, and an ×. A logged cell isn't a button (a tap opens the app, where changes are made).
struct MyGrid: View {
    let s: TodaySummary
    let rows: [TodaySummary.Row]
    let cell: CGFloat
    let titles: Bool
    let selection: CellSelection?

    var colors: CellColors { CellColors(hue: s.myHue) }
    var days: [String] { s.hasYesterday ? [s.yesterday, s.today] : [s.today] }

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: titles ? 8 : 6, verticalSpacing: titles ? 5 : 6) {
            GridRow {
                Color.clear.frame(width: 1, height: 1).gridCellUnsizedAxes([.horizontal, .vertical])
                if titles { Color.clear.frame(height: 1).gridCellUnsizedAxes(.vertical) }
                ForEach(days, id: \.self) { d in
                    DayHeader(day: d, isToday: d == s.today).frame(width: cell)
                }
            }
            ForEach(rows) { r in
                GridRow {
                    CommitmentTag(icon: r.icon, code: r.code, color: colors.fill, size: cell * 0.62)
                    if titles {
                        if let sel = chosen(r) {
                            HStack(spacing: 6) {
                                Text(r.title ?? r.code ?? "")
                                    .font(.caption).foregroundStyle(Palette.text).lineLimit(1)
                                Spacer(minLength: 0)
                                Choices(s: s, row: r, day: sel.day, colors: colors, cell: cell * 0.85)
                            }
                            .frame(maxWidth: .infinity)
                        } else {
                            Text(r.title ?? r.code ?? "")
                                .font(.caption).foregroundStyle(Palette.text2).lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    ForEach(days, id: \.self) { d in cellFor(r, on: d, picking: chosen(r)?.day == d) }
                }
            }
        }
    }

    private func chosen(_ r: TodaySummary.Row) -> CellSelection? {
        guard let sel = selection, sel.journeyId == s.journeyId, sel.commitmentId == r.id, s.canLog(sel.day) else { return nil }
        let mark = sel.day == s.today ? r.mark : r.yesterday
        return mark == .open ? sel : nil   // logged since: nothing to choose
    }

    @ViewBuilder private func cellFor(_ r: TodaySummary.Row, on day: String, picking: Bool) -> some View {
        let mark = (day == s.today ? r.mark : r.yesterday) ?? .open
        let exists = day == s.today || r.yesterday != nil
        if exists && mark == .open && s.canLog(day) {
            Button(intent: SelectCellIntent(journeyId: s.journeyId, commitmentId: r.id, day: day)) {
                CellView(mark: .open, colors: colors, size: cell, open: true)
                    .overlay(RoundedRectangle(cornerRadius: cell * 0.14, style: .continuous)
                        .strokeBorder(picking ? colors.fill : .clear, lineWidth: 2))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(r.title ?? r.code ?? "Commitment"), \(day == s.today ? "today" : "yesterday"): not logged. Tap to log.")
        } else if exists {
            CellView(mark: mark, colors: colors, size: cell, open: mark == .open && s.canLog(day))
        } else {
            Color.clear.frame(width: cell, height: cell)
        }
    }
}

/// A small widget's choices: which commitment and day, then the three cells and ×.
struct ChoicePanel: View {
    let s: TodaySummary
    let row: TodaySummary.Row
    let day: String
    let colors: CellColors

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                CommitmentTag(icon: row.icon, code: row.code, color: colors.fill, size: 16)
                Text(row.title ?? row.code ?? "").font(.caption.weight(.semibold)).foregroundStyle(Palette.text).lineLimit(1)
            }
            Text(day == s.today ? "Today" : "Yesterday").font(.caption2).foregroundStyle(Palette.text3)
            Choices(s: s, row: row, day: day, colors: colors, cell: 26)
        }
    }
}

/// One row's choices: the three cells as they'd look once logged (Level 2 rows: done and skip only), then ×.
private struct Choices: View {
    let s: TodaySummary
    let row: TodaySummary.Row
    let day: String
    let colors: CellColors
    let cell: CGFloat

    var body: some View {
        HStack(spacing: 5) {
            ForEach(row.lockIn ? [TodaySummary.Mark.done, .skip] : [.done, .skip, .fail], id: \.self) { m in
                Button(intent: LogCellIntent(journeyId: s.journeyId, commitmentId: row.id, day: day, status: m.rawValue)) {
                    CellView(mark: m, colors: colors, size: cell)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Log \(CellView.say(m).lowercased())")
            }
            Button(intent: CancelSelectionIntent()) {
                Image(systemName: "xmark")
                    .font(.system(size: cell * 0.42, weight: .semibold))
                    .foregroundStyle(Palette.text3)
                    .frame(width: cell * 0.8, height: cell)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel")
        }
    }
}
