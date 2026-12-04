import WidgetKit
import SwiftUI
import BonflowerKit

struct TodayView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch entry.result {
        case .summary(let s): TodayBoard(s: s, family: family, stale: false, ui: entry.ui)
        case .offline(let s?): TodayBoard(s: s, family: family, stale: true, ui: entry.ui)
        default: messageFor(entry.result, family: family)
        }
    }
}

/// One of your rows on the day the widget shows, with that day's mark.
struct DayRow: Identifiable {
    let row: TodaySummary.Row
    let mark: TodaySummary.Mark
    var id: String { row.id }
    var title: String { row.title ?? row.code ?? "" }
}

/// The Today widget (design canvas "Bonflower widgets v3"): one row per commitment with one cell to tap, a
/// Yesterday / Today switch, and the choices in place of the title. Medium shows three rows (open ones first once
/// there are more than three, with arrows past five); Large shows up to five with your friends underneath, or six a
/// page with arrows past five.
struct TodayBoard: View {
    let s: TodaySummary
    let family: WidgetFamily
    let stale: Bool
    let ui: WidgetUI

    var colors: CellColors { CellColors(hue: s.myHue) }
    var mine: Color { .player(s.myHue) }

    var showingYesterday: Bool { ui.todayShowsYesterday && s.hasYesterday && s.phase == .active }
    var day: String { showingYesterday ? s.yesterday : s.today }
    var canLogDay: Bool { s.canLog(day) }

    /// The rows that exist on the shown day.
    var rows: [DayRow] {
        s.rows.compactMap { r in
            if showingYesterday { return r.yesterday.map { DayRow(row: r, mark: $0) } }
            return DayRow(row: r, mark: r.mark)
        }
    }
    var logged: Int { rows.filter { $0.mark != .open }.count }
    var allLogged: Bool { !rows.isEmpty && logged == rows.count }
    var countText: String { allLogged ? "All logged" : "\(logged) of \(rows.count)" }
    /// Yesterday can still be filled in and has an empty cell: the dot beside its tab.
    var yesterdayWaiting: Bool {
        s.phase == .active && s.hasYesterday && s.canLog(s.yesterday) && s.rows.contains { $0.yesterday == .open }
    }

    /// The row whose choices are open, if it's on the shown day and still empty.
    var choosing: String? {
        guard let sel = ui.selection, sel.journeyId == s.journeyId, sel.day == day, canLogDay,
              rows.contains(where: { $0.id == sel.commitmentId && $0.mark == .open }) else { return nil }
        return sel.commitmentId
    }

    /// Open rows first, then the rest, each in board order.
    var openFirst: [DayRow] { rows.filter { $0.mark == .open } + rows.filter { $0.mark != .open } }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text(inlineText)
        case .systemSmall: small.padding(14)
        case .systemLarge: large.padding(16)
        default: medium.padding(.vertical, 14).padding(.horizontal, 16)
        }
    }

    // MARK: Medium

    struct Paging { let rows: [DayRow]; let page: Int; let pages: Int }

    /// Medium: up to 3 rows as they are; 4 or 5, open ones first (the strip shows them all); 6 to 8, pages of 3.
    var mediumPage: Paging {
        let all = rows
        if all.count <= 3 { return Paging(rows: all, page: 0, pages: 1) }
        if all.count <= 5 { return Paging(rows: Array(openFirst.prefix(3)), page: 0, pages: 1) }
        return paged(openFirst, size: 3, key: "medium")
    }

    func paged(_ list: [DayRow], size: Int, key: String) -> Paging {
        let pages = max(1, (list.count + size - 1) / size)
        let page = min(max(0, ui.page(key)), pages - 1)
        return Paging(rows: Array(list.dropFirst(page * size).prefix(size)), page: page, pages: pages)
    }

    private var medium: some View {
        let p = mediumPage
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 14) {
                dayTabs
                Spacer(minLength: 0)
                if stale { offlineMark }
                if rows.count > 3 && phaseNote == nil {
                    Strip(rows: rows, colors: colors, size: rows.count > 5 ? 9 : 10, outlined: p.pages > 1 ? Set(p.rows.map(\.id)) : [])
                } else {
                    if phaseNote == nil { Text(countText).font(.system(size: 12)).foregroundStyle(Palette.text3) }
                    Hearts(s: s, size: 10)
                }
            }
            .frame(height: 18)
            if let note = phaseNote {
                Spacer(minLength: 0)
                Text(note).font(.title3.weight(.semibold)).foregroundStyle(Palette.text)
                Spacer(minLength: 0)
            } else if rows.count > 3 && allLogged {
                Spacer(minLength: 0)
                Across(rows: rows, colors: colors, cell: rows.count > 5 ? 26 : 34, icon: 16, gap: 8)
                Spacer(minLength: 0)
            } else {
                HStack(alignment: .top, spacing: 8) {
                    VStack(spacing: 3) {
                        ForEach(p.rows) { r in rowView(r, height: 30, cell: 26) }
                    }
                    if p.pages > 1 && choosing == nil { Rail(page: p.page, pages: p.pages, family: "medium") }
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: Large

    var largePage: Paging {
        rows.count <= 5 ? Paging(rows: rows, page: 0, pages: 1) : paged(rows, size: 6, key: "large")
    }

    private var large: some View {
        let p = largePage
        let few = rows.count <= 3
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(s.challengeName).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.text).lineLimit(1)
                if let d = s.dayNumber { Text("Day \(d)").font(.system(size: 13)).foregroundStyle(Palette.text3).lineLimit(1) }
                Spacer(minLength: 0)
                if stale { offlineMark }
                if phaseNote == nil { Text(countText).font(.system(size: 12)).foregroundStyle(Palette.text3) }
                Hearts(s: s, size: 10)
            }
            .frame(height: 20)
            if let note = phaseNote {
                Text(note).font(.title3.weight(.semibold)).foregroundStyle(Palette.text).padding(.top, 16)
            } else {
                if s.hasYesterday {
                    Segmented(s: s, showingYesterday: showingYesterday, dot: yesterdayWaiting).padding(.top, 10)
                }
                HStack(alignment: .top, spacing: 8) {
                    VStack(spacing: 2) {
                        ForEach(p.rows) { r in rowView(r, height: p.pages > 1 || few ? 34 : 32, cell: few ? 28 : 26) }
                    }
                    if p.pages > 1 && choosing == nil {
                        Rail(page: p.page, pages: p.pages, family: "large").frame(maxHeight: .infinity)
                    }
                }
                .padding(.top, 8)
                .frame(maxHeight: p.pages > 1 ? .infinity : nil, alignment: .top)
                if p.pages == 1 && !s.friends.isEmpty {
                    Rectangle().fill(Palette.rule).frame(height: 1).padding(.top, 10)
                    HStack {
                        Text("Friends today").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.text3)
                        Spacer(minLength: 0)
                        Text("\(s.friendsDoneCount) of \(s.friends.count) done").font(.system(size: 12)).foregroundStyle(Palette.text3)
                    }
                    .frame(height: 14)
                    .padding(.top, 10)
                    if few {
                        VStack(spacing: 4) {
                            ForEach(s.friends.prefix(rows.count == 3 ? 3 : 4)) { f in FriendLine(f: f) }
                        }
                        .padding(.top, 8)
                    } else {
                        FaceStrip(friends: s.friends).padding(.top, 8)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Small

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let id = choosing, let r = rows.first(where: { $0.id == id }) {
                SmallChoices(s: s, row: r, day: day, colors: colors)
            } else {
                HStack(spacing: 4) {
                    Text(phaseNote == nil ? (showingYesterday ? "Yesterday" : "Today") : s.challengeName)
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.text).lineLimit(1)
                    Spacer(minLength: 0)
                    if stale { offlineMark }
                    Hearts(s: s, size: 9)
                }
                .frame(height: 16)
                Spacer(minLength: 0)
                if let note = phaseNote {
                    Text(note).font(.headline).foregroundStyle(Palette.text)
                } else {
                    smallCells
                }
                Spacer(minLength: 0)
                if phaseNote == nil { smallFooter }
            }
        }
    }

    @ViewBuilder private var smallCells: some View {
        let n = rows.count
        if n <= 5 {
            let cell: CGFloat = n <= 3 ? 34 : n == 4 ? 28 : 22
            HStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                    if i > 0 { Spacer(minLength: 2) }
                    VStack(spacing: n <= 3 ? 7 : 6) {
                        CommitmentTag(icon: r.row.icon, code: r.row.code, color: colors.fill, size: n <= 3 ? 16 : n == 4 ? 14 : 13)
                        cellButton(r, size: cell, choosingThis: false)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            // 6 to 8: two rows of four.
            VStack(spacing: 8) {
                ForEach([Array(rows.prefix(4)), Array(rows.dropFirst(4))], id: \.first?.id) { line in
                    HStack(spacing: 0) {
                        ForEach(Array(line.enumerated()), id: \.element.id) { i, r in
                            if i > 0 { Spacer(minLength: 2) }
                            VStack(spacing: 4) {
                                CommitmentTag(icon: r.row.icon, code: r.row.code, color: colors.fill, size: 12)
                                cellButton(r, size: 22, choosingThis: false)
                            }
                        }
                        if line.count < 4 { ForEach(0..<(4 - line.count), id: \.self) { _ in Spacer(minLength: 2); Color.clear.frame(width: 22, height: 1) } }
                    }
                }
            }
        }
    }

    private var smallFooter: some View {
        HStack(spacing: 5) {
            if showingYesterday {
                Text("\(DayHeader.weekdayLong(s.yesterday)) \(Int(s.yesterday.suffix(2)) ?? 0) · \(allLogged ? "all logged" : "\(rows.count - logged) left")")
                Spacer(minLength: 0)
                Button(intent: ShowDayIntent(widget: "today", yesterday: false)) {
                    Text("Today").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.text2)
                }
                .buttonStyle(.plain)
            } else {
                Text(allLogged ? "All logged" : "\(rows.count - logged) left")
                if yesterdayWaiting {
                    Text("·")
                    Button(intent: ShowDayIntent(widget: "today", yesterday: true)) {
                        HStack(spacing: 5) { Dot(color: mine); Text("Yesterday") }
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.text3)
        .frame(height: 14)
    }

    // MARK: Pieces

    /// "Yesterday •  Today" on Medium (just the challenge's name before it starts or after it ends).
    @ViewBuilder private var dayTabs: some View {
        if s.phase != .active {
            Text(s.challengeName).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.text).lineLimit(1)
        } else {
            if s.hasYesterday {
                Button(intent: ShowDayIntent(widget: "today", yesterday: true)) {
                    HStack(spacing: 4) {
                        Text("Yesterday")
                        if yesterdayWaiting { Dot(color: mine) }
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(showingYesterday ? Palette.text : Palette.text3)
                }
                .buttonStyle(.plain)
            }
            Button(intent: ShowDayIntent(widget: "today", yesterday: false)) {
                Text("Today").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(showingYesterday ? Palette.text3 : Palette.text)
            }
            .buttonStyle(.plain)
        }
    }

    private var offlineMark: some View {
        Image(systemName: "wifi.slash").font(.system(size: 10)).foregroundStyle(Palette.text3)
    }

    /// Icon, title (or the choices, while they're open), and the cell.
    private func rowView(_ r: DayRow, height: CGFloat, cell: CGFloat) -> some View {
        let picking = choosing == r.id
        return HStack(spacing: 9) {
            CommitmentTag(icon: r.row.icon, code: r.row.code, color: colors.fill, size: 16)
            if picking {
                Chips(s: s, row: r.row, day: day, colors: colors)
            } else {
                Text(r.title).font(.system(size: 14))
                    .foregroundStyle(r.mark == .open ? Palette.text : Palette.text2)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            cellButton(r, size: cell, choosingThis: picking)
        }
        .frame(height: height)
    }

    /// An empty cell you can still log is a button that opens (or closes) its choices; a logged cell isn't a button
    /// (a tap opens the app, where changes are made). A day that has closed shows its empty cells as dim blanks.
    @ViewBuilder private func cellButton(_ r: DayRow, size: CGFloat, choosingThis: Bool) -> some View {
        if r.mark == .open && canLogDay {
            Button(intent: SelectCellIntent(journeyId: s.journeyId, commitmentId: r.id, day: day)) {
                ZStack {
                    CellView(mark: .open, colors: colors, size: size, open: true)
                    if choosingThis {
                        RoundedRectangle(cornerRadius: size * 0.14, style: .continuous).strokeBorder(colors.fill, lineWidth: 2)
                        Glyph.cross.stroke(Palette.text3, style: StrokeStyle(lineWidth: size * 0.5 * 2.4 / 16, lineCap: .round))
                            .frame(width: size * 0.5, height: size * 0.5)
                    }
                }
                .frame(width: size, height: size)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(choosingThis ? "Close choices" : "\(r.title), \(showingYesterday ? "yesterday" : "today"): not logged. Tap to log.")
        } else {
            CellView(mark: r.mark, colors: colors, size: size, open: r.mark == .open && canLogDay)
                .accessibilityLabel("\(r.title): \(CellView.say(r.mark))")
        }
    }

    /// Text in place of the rows before the start, after the end, when you're out, or with no commitments.
    var phaseNote: String? {
        switch s.phase {
        case .lobby: return s.daysUntilStart == 1 ? "Starts tomorrow" : "Starts in \(s.daysUntilStart ?? 0) days"
        case .ended: return "Finished"
        case .active: return s.isOut ? "Out of lives" : s.rows.isEmpty ? "No commitments yet" : nil
        }
    }

    // MARK: Lock Screen (view-only: a tap opens Bonflower)

    private var circular: some View {
        Gauge(value: Double(s.loggedCount), in: 0...Double(max(1, s.rows.count))) {
            Text("Today")
        } currentValueLabel: {
            Text("\(s.loggedCount)/\(s.rows.count)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(s.phase == .active ? "Today" : s.challengeName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
                if s.phase == .active { Text("\(s.loggedCount) of \(s.rows.count)").font(.system(size: 13, weight: .medium)).opacity(0.7) }
            }
            if let note = phaseNote {
                Text(note).font(.system(size: 13))
            } else {
                HStack(spacing: s.rows.count <= 3 ? 12 : 0) {
                    ForEach(Array(s.rows.prefix(6).enumerated()), id: \.element.id) { i, r in
                        if i > 0 && s.rows.count > 3 { Spacer(minLength: 2) }
                        VStack(spacing: 3) {
                            CommitmentTag(icon: r.icon, code: r.code, color: .white.opacity(0.85), size: 11)
                            LockCell(mark: r.mark, size: s.rows.count <= 3 ? 18 : 16)
                        }
                    }
                    if s.rows.count > 6 {
                        Spacer(minLength: 2)
                        Text("+\(s.rows.count - 6)").font(.system(size: 11, weight: .semibold)).opacity(0.7)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inlineText: String {
        guard s.phase == .active, !s.rows.isEmpty else { return s.challengeName }
        let left = s.rows.count - s.loggedCount
        return left == 0 ? "Bonflower: all logged" : "Bonflower: \(left) left today"
    }
}

// MARK: - Pieces shared by the sizes

/// The little dot that says yesterday still has an empty cell.
struct Dot: View {
    let color: Color
    var body: some View { Circle().fill(color).frame(width: 5, height: 5) }
}

/// Lives as hearts in your color (filled for the ones left).
struct Hearts: View {
    let s: TodaySummary
    var size: CGFloat = 10

    var body: some View {
        if let left = s.livesLeft, let total = s.livesTotal, s.phase != .lobby, total > 0 {
            HStack(spacing: 2) {
                ForEach(0..<min(total, 5), id: \.self) { i in
                    Image(systemName: i < left ? "heart.fill" : "heart").font(.system(size: size))
                }
            }
            .foregroundStyle(Color.player(s.myHue))
            .accessibilityElement()
            .accessibilityLabel("\(left) of \(total) lives left")
        }
    }
}

/// Every row's cell in a line of mini cells, outlining the ones on the page that's showing.
struct Strip: View {
    let rows: [DayRow]
    let colors: CellColors
    let size: CGFloat
    var outlined: Set<String> = []

    var body: some View {
        HStack(spacing: 3) {
            ForEach(rows) { r in
                CellView(mark: r.mark, colors: colors, size: size, open: true, glyphs: false)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                            .strokeBorder(outlined.contains(r.id) ? Palette.text.opacity(0.5) : .clear, lineWidth: 1)
                            .padding(-2)
                    )
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(rows.filter { $0.mark != .open }.count) of \(rows.count) logged")
    }
}

/// All rows across, icon over cell: Medium's "all logged" look.
struct Across: View {
    let rows: [DayRow]
    let colors: CellColors
    let cell: CGFloat
    let icon: CGFloat
    let gap: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                if i > 0 { Spacer(minLength: 4) }
                VStack(spacing: gap) {
                    CommitmentTag(icon: r.row.icon, code: r.row.code, color: colors.fill, size: icon)
                    CellView(mark: r.mark, colors: colors, size: cell)
                }
            }
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
    }
}

/// The up/down arrows and page dots beside a long list.
struct Rail: View {
    let page: Int
    let pages: Int
    let family: String

    var body: some View {
        VStack(spacing: 0) {
            arrow("chevron.up", to: page - 1, enabled: page > 0, label: "Previous")
            Spacer(minLength: 2)
            VStack(spacing: 4) {
                ForEach(0..<pages, id: \.self) { i in
                    Circle().fill(Palette.text.opacity(i == page ? 1 : 0.3)).frame(width: 4, height: 4)
                }
            }
            .accessibilityHidden(true)
            Spacer(minLength: 2)
            arrow("chevron.down", to: page + 1, enabled: page < pages - 1, label: "Next")
        }
        .padding(.vertical, 4)
        .frame(width: 22)
        .frame(minHeight: 96)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    @ViewBuilder func arrow(_ symbol: String, to target: Int, enabled: Bool, label: String) -> some View {
        let img = Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.text)
            .frame(width: 22, height: 22).contentShape(Rectangle())
        if enabled {
            Button(intent: PageIntent(family: family, page: target)) { img }.buttonStyle(.plain).accessibilityLabel(label)
        } else {
            img.opacity(0.35).accessibilityHidden(true)
        }
    }
}

/// Large's "Yesterday · Fri 11 | Today · Sat 12" switch.
struct Segmented: View {
    let s: TodaySummary
    let showingYesterday: Bool
    let dot: Bool

    var body: some View {
        HStack(spacing: 2) {
            seg("Yesterday · \(DayHeader.weekdayLong(s.yesterday)) \(Int(s.yesterday.suffix(2)) ?? 0)", on: showingYesterday, yesterday: true)
            seg("Today · \(DayHeader.weekdayLong(s.today)) \(Int(s.today.suffix(2)) ?? 0)", on: !showingYesterday, yesterday: false)
        }
        .padding(2)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    func seg(_ title: String, on: Bool, yesterday: Bool) -> some View {
        Button(intent: ShowDayIntent(widget: "today", yesterday: yesterday)) {
            HStack(spacing: 5) {
                Text(title).lineLimit(1)
                if yesterday && dot { Dot(color: .player(s.myHue)) }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(on ? Palette.text : Palette.text2)
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(on ? Palette.track : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// One row's choices as labeled chips: Done, Skip, Didn't happen (Level 2 rows: Done and Skip only).
struct Chips: View {
    let s: TodaySummary
    let row: TodaySummary.Row
    let day: String
    let colors: CellColors
    var fullWidth = false

    static func options(_ row: TodaySummary.Row) -> [TodaySummary.Mark] { row.lockIn ? [.done, .skip] : [.done, .skip, .fail] }
    static func label(_ m: TodaySummary.Mark) -> String { m == .done ? "Done" : m == .skip ? "Skip" : "Didn’t happen" }

    var body: some View {
        if fullWidth {
            VStack(spacing: 6) { ForEach(Self.options(row), id: \.self) { m in chip(m) } }
        } else {
            HStack(spacing: 5) { ForEach(Self.options(row), id: \.self) { m in chip(m) } }
        }
    }

    func chip(_ m: TodaySummary.Mark) -> some View {
        Button(intent: LogCellIntent(journeyId: s.journeyId, commitmentId: row.id, day: day, status: m.rawValue)) {
            HStack(spacing: fullWidth ? 7 : 4) {
                CellView(mark: m, colors: colors, size: fullWidth ? 14 : 12, glyphWeight: 3)
                Text(Self.label(m)).font(.system(size: fullWidth ? 13 : 12, weight: .medium)).foregroundStyle(Palette.text)
                    .lineLimit(1).fixedSize()
                if fullWidth { Spacer(minLength: 0) }
            }
            .padding(.leading, fullWidth ? 8 : 6)
            .padding(.trailing, fullWidth ? 8 : 7)
            .frame(height: fullWidth ? 28 : 26)
            .background(Palette.soft, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Log \(CellView.say(m).lowercased())")
    }
}

/// Small: the whole widget becomes the choices for one cell.
struct SmallChoices: View {
    let s: TodaySummary
    let row: DayRow
    let day: String
    let colors: CellColors

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                CommitmentTag(icon: row.row.icon, code: row.row.code, color: colors.fill, size: 16)
                Text(row.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.text).lineLimit(1)
                Spacer(minLength: 0)
                Button(intent: CancelSelectionIntent()) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.text3)
                        .frame(width: 18, height: 18).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            .frame(height: 16)
            Chips(s: s, row: row.row, day: day, colors: colors, fullWidth: true)
            Spacer(minLength: 0)
        }
    }
}

/// A friend on the Today widget's Large: face, name, how long ago, and their cells for today.
struct FriendLine: View {
    let f: TodaySummary.Friend

    var body: some View {
        let colors = CellColors(hue: f.hue)
        HStack(spacing: 9) {
            Face(f, size: 22)
            Text(f.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.text).lineLimit(1)
            Text(shortAgo(f.lastActive)).font(.system(size: 12)).foregroundStyle(Palette.text3).lineLimit(1)
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                ForEach(f.cells.prefix(8)) { c in CellView(mark: c.mark, colors: colors, size: f.cells.count > 5 ? 12 : 16) }
            }
        }
        .frame(height: 26)
    }
}

/// Large with 4 or 5 rows: friends shrink to faces, each with its segment bar, then +N.
struct FaceStrip: View {
    let friends: [TodaySummary.Friend]

    var body: some View {
        let shown = Array(friends.prefix(friends.count > 8 ? 7 : 8))
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, f in
                if i > 0 { Spacer(minLength: 2) }
                VStack(spacing: 4) {
                    Face(f, size: 28)
                    SegmentBar(marks: f.marks(yesterday: false), color: .player(f.hue), width: 24)
                }
                .opacity(f.isDone() ? 1 : GroupLook.dim)
            }
            if friends.count > shown.count {
                Spacer(minLength: 2)
                Text("+\(friends.count - shown.count)")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.text2)
                    .frame(width: 28, height: 28)
                    .background(Palette.soft, in: Circle())
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(friends.filter { $0.isDone() }.count) of \(friends.count) friends done today")
    }
}

/// A Lock Screen cell: iOS tints these widgets, so the cells keep their shapes (filled, ring, ×) and drop color.
struct LockCell: View {
    let mark: TodaySummary.Mark
    var size: CGFloat = 16

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
        ZStack {
            switch mark {
            case .done:
                shape.fill(.white)
                Glyph.check.stroke(.black, style: StrokeStyle(lineWidth: size * 0.6 * 2.6 / 16, lineCap: .round, lineJoin: .round))
                    .frame(width: size * 0.6, height: size * 0.6)
            case .skip:
                shape.fill(.white)
            case .fail:
                shape.fill(.white.opacity(0.3))
                Glyph.cross.stroke(.white, style: StrokeStyle(lineWidth: size * 0.6 * 2.6 / 16, lineCap: .round))
                    .frame(width: size * 0.6, height: size * 0.6)
            case .open:
                shape.strokeBorder(.white.opacity(0.55), lineWidth: 1.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(CellView.say(mark))
    }
}
