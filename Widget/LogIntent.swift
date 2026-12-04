import AppIntents
import WidgetKit
import BonflowerKit

// Logging from the widget is two taps and one write: a tap on an empty cell asks (SelectCellIntent shows that
// row's choices in place), a tap on a choice logs it (LogCellIntent). A logged cell is never changed from the
// widget: different statuses affect lives differently, so changes go through the app's board.
//
// Speed: every tap except the log itself is drawn from the saved copy on the phone (UIStore marks the reload as
// quick), so choices, day tabs and paging show at once. A log saves the new cell to that copy first, redraws, then
// sends one PUT; the board is fetched again quietly a couple of minutes later.

/// Tap on an empty cell: show its choices. Tapping the same cell again closes them.
struct SelectCellIntent: AppIntent {
    static var title: LocalizedStringResource = "Choose how a day went"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Challenge") var journeyId: String
    @Parameter(title: "Commitment") var commitmentId: String
    @Parameter(title: "Day") var day: String

    init() {}

    init(journeyId: String, commitmentId: String, day: String) {
        self.journeyId = journeyId
        self.commitmentId = commitmentId
        self.day = day
    }

    func perform() async throws -> some IntentResult {
        UIStore.update { ui in
            if ui.selection?.commitmentId == commitmentId && ui.selection?.day == day {
                ui.selection = nil
            } else {
                ui.selection = CellSelection(journeyId: journeyId, commitmentId: commitmentId, day: day)
            }
        }
        return .result()
    }
}

/// The × that closes the choices.
struct CancelSelectionIntent: AppIntent {
    static var title: LocalizedStringResource = "Cancel"
    static var isDiscoverable: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        UIStore.update { $0.selection = nil }
        return .result()
    }
}

/// A choice: done, skip, or didn't happen (never offered on Level 2 rows). One PUT /api/me/entries.
struct LogCellIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a commitment"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Challenge") var journeyId: String
    @Parameter(title: "Commitment") var commitmentId: String
    @Parameter(title: "Day") var day: String
    @Parameter(title: "Status") var status: String

    init() {}

    init(journeyId: String, commitmentId: String, day: String, status: String) {
        self.journeyId = journeyId
        self.commitmentId = commitmentId
        self.day = day
        self.status = status
    }

    func perform() async throws -> some IntentResult {
        UIStore.update { $0.selection = nil }
        guard ["done", "skip", "fail"].contains(status) else { return .result() }
        let (j, c, d) = (journeyId, commitmentId, day)
        await WidgetLoader.log(journeyId: j, commitmentId: c, day: d, status: status,
                               credentials: CredentialStore.load(),
                               changed: {
                                   // This log finished the day: the redraw carries the board's day-complete glow.
                                   if let s = SummaryCache.load(j), s.journeyId == j, let n = s.completedRows(on: d) {
                                       UIStore.update { $0.celebrate = Celebration(day: d, commitmentId: c, at: Date(), rows: n) }
                                   }
                                   WidgetCenter.shared.reloadAllTimelines()
                               })
        // The reload after this one draws the saved copy too (now confirmed, or put back if the server said no).
        UIStore.markQuick()
        return .result()
    }
}

extension TodaySummary {
    /// The number of rows on `day` if every one of them is logged, else nil.
    func completedRows(on day: String) -> Int? {
        let marks: [Mark] = day == today ? rows.map(\.mark) : day == yesterday ? rows.compactMap(\.yesterday) : []
        return !marks.isEmpty && !marks.contains(.open) ? marks.count : nil
    }
}

/// The Yesterday and Today tabs.
struct ShowDayIntent: AppIntent {
    static var title: LocalizedStringResource = "Show a day"
    static var isDiscoverable: Bool = false

    /// "today" (the Today widget) or "friends".
    @Parameter(title: "Widget") var widget: String
    @Parameter(title: "Yesterday") var yesterday: Bool

    init() {}

    init(widget: String, yesterday: Bool) {
        self.widget = widget
        self.yesterday = yesterday
    }

    func perform() async throws -> some IntentResult {
        UIStore.update { ui in
            if widget == "friends" {
                ui.friendsShowYesterday = yesterday
            } else {
                ui.todayShowsYesterday = yesterday
                ui.selection = nil
                ui.pages = [:]
            }
        }
        return .result()
    }
}

/// The up and down arrows beside a long list of commitments.
struct PageIntent: AppIntent {
    static var title: LocalizedStringResource = "Show more commitments"
    static var isDiscoverable: Bool = false

    /// "medium" or "large".
    @Parameter(title: "Size") var family: String
    @Parameter(title: "Page") var page: Int

    init() {}

    init(family: String, page: Int) {
        self.family = family
        self.page = page
    }

    func perform() async throws -> some IntentResult {
        UIStore.update { ui in
            ui.pages[family] = max(0, page)
            ui.selection = nil
        }
        return .result()
    }
}

/// Edit Widget on the Friends widget: how the large size shows your group.
enum FriendsStyle: String, AppEnum {
    case rings, bars, list

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Style"
    static var caseDisplayRepresentations: [FriendsStyle: DisplayRepresentation] = [
        .rings: "Whole group, rings",
        .bars: "Whole group, bars",
        .list: "Most recent, as a list",
    ]
}

struct FriendsConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Friends"
    static var description = IntentDescription("Choose how the widget shows your group, and which challenge.")

    @Parameter(title: "Show", default: .rings) var style: FriendsStyle
    @Parameter(title: "Challenge") var challenge: ChallengeEntity?

    init() {}

    init(style: FriendsStyle) { self.style = style }
}
