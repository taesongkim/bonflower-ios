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

    // MARK: Lists that slide
    //
    // Both days' lists are drawn side by side and every page of a day's list is drawn in one column, inside a clipped
    // window. A day switch or a page moves the window (Bonflower's 150ms ease-out), so the list reads as one
    // continuous strip instead of crossfading between pictures.

    /// The rows that exist on one day, with that day's marks.
    func dayRows(_ y: Bool) -> [DayRow] {
        s.rows.compactMap { r in
            if y { return r.yesterday.map { DayRow(row: r, mark: $0) } }
            return DayRow(row: r, mark: r.mark)
        }
    }

    func openFirst(_ list: [DayRow]) -> [DayRow] { list.filter { $0.mark == .open } + list.filter { $0.mark != .open } }

    /// Medium's order for a day: as they are up to 3; open ones first past that.
    func mediumList(_ y: Bool) -> [DayRow] {
        let r = dayRows(y)
        return r.count <= 3 ? r : openFirst(r)
    }

    /// The page showing for a family on day `y` (the day that isn't showing always sits at its first page).
    func page(_ key: String, y: Bool, count: Int, size: Int) -> Int {
        guard y == showingYesterday else { return 0 }
        let pages = max(1, (count + size - 1) / size)
        return min(max(0, ui.page(key)), pages - 1)
    }

    /// The two days side by side in a clipped window of `height`, slid to the day that's showing. The window reaches
    /// a little past the list on every side (`inset`: 6 across, the row gap up and down) so the day-complete glow and
    /// the open cell's ring aren't cut off at the edges, without showing the next page.
    @ViewBuilder func dayWindow<P: View>(height: CGFloat, rowGap: CGFloat, @ViewBuilder panel: @escaping (Bool) -> P) -> some View {
        let h = Sparkle.reach, v = Sparkle.reach
        let days = s.hasYesterday && s.phase == .active ? [true, false] : [false]
        GeometryReader { geo in
            let w = geo.size.width
            HStack(alignment: .top, spacing: 24 - 2 * h) {
                ForEach(days, id: \.self) { y in
                    panel(y).padding(.horizontal, h).padding(.vertical, v)
                        .frame(width: w, height: geo.size.height, alignment: .top).clipped()
                }
            }
            .offset(x: days.count == 2 && !showingYesterday ? -(w + 24 - 2 * h) : 0)
            .animation(Motion.slide, value: showingYesterday)
        }
        .clipped()
        .padding(.horizontal, -h).padding(.vertical, -v)
        .frame(height: height)
    }

    // MARK: Medium

    static let mediumRow: CGFloat = 30
    static let mediumGap: CGFloat = 3

    var mediumPages: Int { rows.count > 5 ? (rows.count + 2) / 3 : 1 }
    var mediumPageNow: Int { mediumPages > 1 ? page("medium", y: showingYesterday, count: rows.count, size: 3) : 0 }

    private var medium: some View {
        let ordered = mediumList(showingYesterday)
        let pages = mediumPages, pageNow = mediumPageNow
        let windowH = 3 * Self.mediumRow + 2 * Self.mediumGap
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 14) {
                dayTabs
                Spacer(minLength: 0)
                if stale { offlineMark }
                if rows.count > 3 && phaseNote == nil {
                    Strip(rows: ordered, colors: colors, size: 8,
                          window: pages > 1 ? pageNow * 3..<min(ordered.count, pageNow * 3 + 3) : nil)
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
            } else {
                HStack(alignment: .top, spacing: 8) {
                    mediumPanel(ordered, page: pageNow)
                        .frame(maxWidth: .infinity, alignment: .top)
                        .frame(height: windowH, alignment: .top)
                        .padding(Sparkle.reach)
                        .clipped()
                        .padding(-Sparkle.reach)
                    if pages > 1 && choosing == nil { Rail(page: pageNow, pages: pages, family: "medium") }
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// Medium's rows for the shown day. The titles stay put when the day switches; only each row's cell slides
    /// (Justin, Dec 4). Paging slides the whole list up or down.
    private func mediumPanel(_ list: [DayRow], page pg: Int) -> some View {
        let shown = list.count <= 5 ? Array(list.prefix(3)) : list
        return VStack(spacing: Self.mediumGap) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { i, r in
                rowView(r, y: showingYesterday, index: i, list: shown, height: Self.mediumRow, cell: 26, slideCell: true)
                    // Rows off the page hide, so the window can reach past the list for the sparkle and glow.
                    .opacity(list.count <= 5 || i / 3 == pg ? 1 : 0)
            }
        }
        .offset(y: -CGFloat(list.count > 5 ? pg : 0) * 3 * (Self.mediumRow + Self.mediumGap))
        .animation(Motion.slide, value: pg)
    }

    /// One row's cell for both days side by side in a one-cell window, slid to the day that's showing. The day that
    /// isn't showing draws its cell without a button, so a tap beside the window can't reach it.
    private func slidingCell(_ r: DayRow, index: Int, list: [DayRow], size: CGFloat, picking: Bool) -> some View {
        let gap: CGFloat = 40   // wider than the sparkle's reach, so the other day's cell never shows in the window
        let both = s.hasYesterday && s.phase == .active
        return HStack(spacing: gap) {
            if both { dayCell(r.row, y: true, index: index, list: list, size: size, picking: picking) }
            dayCell(r.row, y: false, index: index, list: list, size: size, picking: picking)
        }
        .offset(x: both && !showingYesterday ? -(size + gap) : 0)
        .animation(Motion.slide, value: showingYesterday)
        .frame(width: size, height: size, alignment: .leading)
        .padding(Sparkle.reach)
        .clipped()
        .padding(-Sparkle.reach)
    }

    @ViewBuilder private func dayCell(_ row: TodaySummary.Row, y: Bool, index: Int, list: [DayRow], size: CGFloat, picking: Bool) -> some View {
        let shownDay = y == showingYesterday
        if let mark = y ? row.yesterday : row.mark {
            let r = DayRow(row: row, mark: mark)
            cellButton(r, y: y, size: size, choosingThis: shownDay && picking, live: shownDay)
                .overlay { if shownDay { celebration(r, y: y, index: index, list: list, size: size) } }
                .overlay { Sparkle(on: shownDay && mark == .done, seed: Sparkle.hash(row.id + (y ? s.yesterday : s.today)), color: colors.fill, size: size) }
        } else {
            Color.clear.frame(width: size, height: size)
        }
    }

    // MARK: Large

    func largeRowHeight(_ n: Int) -> CGFloat { n > 5 || n <= 3 ? 34 : 32 }

    /// Height of one day's list on Large: six rows a page past five.
    func largeListHeight(_ y: Bool) -> CGFloat {
        let n = dayRows(y).count
        let shown = min(n, 6)
        guard shown > 0 else { return 0 }
        return CGFloat(shown) * largeRowHeight(n) + CGFloat(shown - 1) * 2
    }

    private func largePanel(_ y: Bool) -> some View {
        let list = dayRows(y)
        let h = largeRowHeight(list.count)
        let pg = list.count > 5 ? page("large", y: y, count: list.count, size: 6) : 0
        return VStack(spacing: 2) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, r in
                rowView(r, y: y, index: i, list: list, height: h, cell: list.count <= 3 ? 28 : 26)
                    .opacity(list.count <= 5 || i / 6 == pg ? 1 : 0)
            }
        }
        .offset(y: -CGFloat(pg) * 6 * (h + 2))
        .animation(Motion.slide, value: pg)
    }

    private var large: some View {
        let n = rows.count
        let pages = n > 5 ? (n + 5) / 6 : 1
        let pageNow = pages > 1 ? page("large", y: showingYesterday, count: n, size: 6) : 0
        let few = n <= 3
        let windowH = max(largeListHeight(false), s.hasYesterday ? largeListHeight(true) : 0)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(s.challengeName).font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.text).lineLimit(1)
                if let d = s.dayNumber { Text("Day \(d)").font(.system(size: 13)).foregroundStyle(Palette.text3).lineLimit(1) }
                Spacer(minLength: 0)
                if stale { offlineMark }
                if phaseNote == nil { Text(countText).font(.system(size: 12)).foregroundStyle(Palette.text3) }
            }
            .frame(height: 20)
            if let note = phaseNote {
                Text(note).font(.title3.weight(.semibold)).foregroundStyle(Palette.text).padding(.top, 16)
            } else {
                if s.hasYesterday {
                    Segmented(s: s, showingYesterday: showingYesterday, dot: yesterdayWaiting).padding(.top, 10)
                }
                HStack(alignment: .top, spacing: 8) {
                    dayWindow(height: windowH, rowGap: 2) { y in largePanel(y) }
                    if pages > 1 && choosing == nil {
                        Rail(page: pageNow, pages: pages, family: "large").frame(height: windowH)
                    }
                }
                .padding(.top, 8)
                if pages == 1 && !s.friends.isEmpty {
                    // The friends section only when all of it fits below the rows; otherwise none of it (Dec 4).
                    ViewThatFits(in: .vertical) {
                        largeFriends(few: few, n: n)
                        Color.clear.frame(height: 0)
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func largeFriends(few: Bool, n: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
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
                    ForEach(s.friends.prefix(n == 3 ? 3 : 4)) { f in FriendLine(f: f, today: s.today, most: s.friends.prefix(n == 3 ? 3 : 4).map(\.cells.count).max() ?? 0) }
                }
                .padding(.top, 8)
            } else {
                FaceStrip(friends: s.friends).padding(.top, 8)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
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
                        cellButton(r, y: showingYesterday, size: cell, choosingThis: false)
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
                                cellButton(r, y: showingYesterday, size: 22, choosingThis: false)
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

    /// Icon, title (or the choices, while they're open), and the cell, for a row on day `y`.
    private func rowView(_ r: DayRow, y: Bool, index: Int, list: [DayRow], height: CGFloat, cell: CGFloat, slideCell: Bool = false) -> some View {
        let picking = y == showingYesterday && choosing == r.id
        return HStack(spacing: 9) {
            CommitmentTag(icon: r.row.icon, code: r.row.code, color: colors.fill, size: 16)
            ZStack(alignment: .leading) {
                if picking {
                    Chips(s: s, row: r.row, day: day, colors: colors)
                        .transition(AnyTransition.opacity.combined(with: .offset(x: 8)).animation(Motion.chips))
                } else {
                    Text(r.title).font(.system(size: 14))
                        .foregroundStyle(r.mark == .open ? Palette.text : Palette.text2)
                        .lineLimit(1)
                        .transition(AnyTransition.opacity.animation(Motion.fast))
                }
            }
            Spacer(minLength: 0)
            if slideCell {
                slidingCell(r, index: index, list: list, size: cell, picking: picking)
            } else {
                cellButton(r, y: y, size: cell, choosingThis: picking)
                    .overlay { celebration(r, y: y, index: index, list: list, size: cell) }
                    .overlay { Sparkle(on: r.mark == .done, seed: Sparkle.hash(r.id + (y ? s.yesterday : s.today)), color: colors.fill, size: cell) }
            }
        }
        .frame(height: height)
    }

    /// The day-complete glow (dayfx.js): a white outline lights each cell of the finished day, starting at the cell
    /// that finished it and cascading one step (75ms) per row away, then fades.
    @ViewBuilder private func celebration(_ r: DayRow, y: Bool, index: Int, list: [DayRow], size: CGFloat) -> some View {
        if let c = ui.celebrate, c.day == (y ? s.yesterday : s.today), y == showingYesterday {
            let origin = list.firstIndex { $0.id == c.commitmentId } ?? index
            let delay = Double(abs(index - origin)) * Motion.glowStep
            RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
                .strokeBorder(Color.white, lineWidth: 1)
                .shadow(color: Color.white.opacity(0.9), radius: 1.5)
                .shadow(color: Color.white.opacity(0.5), radius: 3)
                // Rests invisible: the outline lights as it's inserted and fades out within the same redraw, so it
                // never waits on a later widget update to go away (iOS can hold those back for minutes).
                // Like the sparkle: at rest it's scaled to nothing, so it can never stick. Inserted, iOS's own scale
                // transition shows it full size, holds, and collapses it away (widgets ignore custom transitions).
                .scaleEffect(Sparkle.rest)
                .transition(.asymmetric(insertion: .scale(scale: 1 / Sparkle.rest).animation(Motion.glowHoldFade.delay(delay)),
                                        removal: .identity))
                .allowsHitTesting(false)
        }
    }

    /// An empty cell you can still log is a button that opens (or closes) its choices; a logged cell isn't a button
    /// (a tap opens the app, where changes are made) and pops in as it's logged, the board's pop. A day that has
    /// closed shows its empty cells as dim blanks.
    @ViewBuilder private func cellButton(_ r: DayRow, y: Bool, size: CGFloat, choosingThis: Bool, live: Bool = true) -> some View {
        let d = y ? s.yesterday : s.today
        if r.mark == .open && s.canLog(d) && !live {
            CellView(mark: .open, colors: colors, size: size, open: true)
        } else if r.mark == .open && s.canLog(d) {
            Button(intent: SelectCellIntent(journeyId: s.journeyId, commitmentId: r.id, day: d)) {
                ZStack {
                    CellView(mark: .open, colors: colors, size: size, open: true)
                    if choosingThis {
                        RoundedRectangle(cornerRadius: size * 0.14, style: .continuous).strokeBorder(colors.fill, lineWidth: 2)
                        Glyph.cross.stroke(Palette.text3, style: StrokeStyle(lineWidth: size * 0.5 * 2.4 / 16, lineCap: .round))
                            .frame(width: size * 0.5, height: size * 0.5)
                    }
                }
                .frame(width: size, height: size)
                .animation(Motion.fast, value: choosingThis)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(choosingThis ? "Close choices" : "\(r.title), \(y ? "yesterday" : "today"): not logged. Tap to log.")
        } else {
            CellView(mark: r.mark, colors: colors, size: size, open: r.mark == .open && s.canLog(d))
                .id("\(r.id)-\(r.mark.rawValue)")
                .transition(.asymmetric(insertion: AnyTransition.scale(scale: r.mark == .fail ? 0.94 : 0.86)
                                            .animation(r.mark == .fail ? Motion.popFail : Motion.pop),
                                        removal: .identity))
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

/// Where the list is: one dot per row, in the list's own order (filled once logged, half-tint for didn't happen, a
/// ring while empty), and one capsule around the dots of the rows in view that slides and stretches as the page
/// changes. Dots, not squares, so a row of squares always means cells (Justin, Dec 4).
struct Strip: View {
    let rows: [DayRow]
    let colors: CellColors
    let size: CGFloat
    var window: Range<Int>? = nil
    static let gap: CGFloat = 5

    var body: some View {
        HStack(spacing: Self.gap) {
            ForEach(rows) { r in dot(r.mark) }
        }
        .padding(.horizontal, 4)
        .overlay(alignment: .leading) {
            if let w = window, !w.isEmpty {
                Capsule(style: .continuous)
                    .strokeBorder(Palette.text.opacity(0.5), lineWidth: 1)
                    .frame(width: CGFloat(w.count) * size + CGFloat(w.count - 1) * Self.gap + 8, height: size + 8)
                    .offset(x: CGFloat(w.lowerBound) * (size + Self.gap))
                    .animation(Motion.slide, value: w.lowerBound)
                    .animation(Motion.slide, value: w.count)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(rows.filter { $0.mark != .open }.count) of \(rows.count) logged")
    }

    @ViewBuilder func dot(_ m: TodaySummary.Mark) -> some View {
        switch m {
        case .done, .skip: Circle().fill(colors.fill).frame(width: size, height: size)
        case .fail: Circle().fill(colors.failFill).frame(width: size, height: size)
        case .open: Circle().strokeBorder(Palette.line2, lineWidth: 1).frame(width: size, height: size)
        }
    }
}

/// All rows across, icon over cell (retired from Medium on Dec 4; kept for a later size).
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

/// Large's Yesterday / Today switch. The highlight slides between the halves.
struct Segmented: View {
    let s: TodaySummary
    let showingYesterday: Bool
    let dot: Bool

    var body: some View {
        HStack(spacing: 2) {
            seg("Yesterday · \(DayHeader.weekdayLong(s.yesterday)) \(Int(s.yesterday.suffix(2)) ?? 0)", on: showingYesterday, yesterday: true)
            seg("Today · \(DayHeader.weekdayLong(s.today)) \(Int(s.today.suffix(2)) ?? 0)", on: !showingYesterday, yesterday: false)
        }
        .background(alignment: .leading) {
            GeometryReader { g in
                RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Palette.track)
                    .frame(width: (g.size.width - 2) / 2, height: g.size.height)
                    .offset(x: showingYesterday ? 0 : (g.size.width + 2) / 2)
                    .animation(Motion.slide, value: showingYesterday)
            }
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
            .animation(Motion.slide, value: on)
            .frame(maxWidth: .infinity, minHeight: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// One row's choices as labeled chips: Success, Skip, Fail (on a Level 2 row, Fail opens the app to confirm).
struct Chips: View {
    let s: TodaySummary
    let row: TodaySummary.Row
    let day: String
    let colors: CellColors
    var fullWidth = false

    static func options(_ row: TodaySummary.Row) -> [TodaySummary.Mark] { [.done, .skip, .fail] }
    /// A Level 2 Fail costs a life and the app asks to confirm it, so on the widget that chip opens the
    /// app instead of logging (Justin, Dec 4).
    static let openApp = URL(string: "bonflower://board")!
    /// copy.js COPY.status (general set): the words the board's check-in popup uses.
    static func label(_ m: TodaySummary.Mark) -> String { m == .done ? "Success" : m == .skip ? "Skip" : "Fail" }

    var body: some View {
        if fullWidth {
            VStack(spacing: 6) { ForEach(Self.options(row), id: \.self) { m in chip(m) } }
        } else {
            HStack(spacing: 5) { ForEach(Self.options(row), id: \.self) { m in chip(m) } }
        }
    }

    @ViewBuilder func chip(_ m: TodaySummary.Mark) -> some View {
        if m == .fail && row.lockIn {
            Link(destination: Self.openApp) { chipFace(m, opensApp: true) }
                .accessibilityLabel("Fail: opens Bonflower to confirm")
        } else {
            Button(intent: LogCellIntent(journeyId: s.journeyId, commitmentId: row.id, day: day, status: m.rawValue)) {
                chipFace(m, opensApp: false)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log \(CellView.say(m).lowercased())")
        }
    }

    func chipFace(_ m: TodaySummary.Mark, opensApp: Bool) -> some View {
        HStack(spacing: fullWidth ? 7 : 4) {
            CellView(mark: m, colors: colors, size: fullWidth ? 14 : 12, glyphWeight: 3)
            Text(Self.label(m)).font(.system(size: fullWidth ? 13 : 12, weight: .medium)).foregroundStyle(Palette.text)
                .lineLimit(1).fixedSize()
            if opensApp {
                Image(systemName: "arrow.up.forward").font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.text3)
            }
            if fullWidth { Spacer(minLength: 0) }
        }
        .padding(.leading, fullWidth ? 8 : 6)
        .padding(.trailing, fullWidth ? 8 : 7)
        .frame(height: fullWidth ? 28 : 26)
        .background(Palette.soft, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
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
    var today: String = ""
    /// The most rows anyone listed has: everyone's cells share the size that fits it.
    var most: Int = 0

    var body: some View {
        let colors = CellColors(hue: f.hue)
        HStack(spacing: 9) {
            Face(f, size: 22)
            Text(f.name).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.text).lineLimit(1)
            Text(shortAgo(f.lastActive)).font(.system(size: 12)).foregroundStyle(Palette.text3).lineLimit(1)
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                ForEach(f.cells.prefix(8)) { c in LiveCell(mark: c.mark, colors: colors, size: max(most, f.cells.count) > 5 ? 12 : 16, key: c.id + today) }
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
