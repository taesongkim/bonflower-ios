import AppIntents
import WidgetKit
import BonflowerKit

// Logging from the widget is two taps and one write: a tap on an empty cell asks (SelectCellIntent shows that
// row's choices in place), a tap on a choice logs it (LogCellIntent). A logged cell is never changed from the
// widget: different statuses affect lives differently, so changes go through the app's board.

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
        let current = SelectionStore.load()
        if current?.commitmentId == commitmentId && current?.day == day {
            SelectionStore.save(nil)
        } else {
            SelectionStore.save(CellSelection(journeyId: journeyId, commitmentId: commitmentId, day: day))
        }
        return .result()
    }
}

/// The × beside the choices.
struct CancelSelectionIntent: AppIntent {
    static var title: LocalizedStringResource = "Cancel"
    static var isDiscoverable: Bool = false

    init() {}

    func perform() async throws -> some IntentResult {
        SelectionStore.save(nil)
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
        SelectionStore.save(nil)
        guard ["done", "skip", "fail"].contains(status) else { return .result() }
        await WidgetLoader.log(journeyId: journeyId, commitmentId: commitmentId, day: day, status: status,
                               credentials: CredentialStore.load())
        return .result()
    }
}
