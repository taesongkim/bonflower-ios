import AppIntents
import WidgetKit
import BonflowerKit

/// A tap on one of your cells in the widget. Writes the next status (TodaySummary.next) through PUT /api/me/entries;
/// WidgetKit reloads the widget when this returns, so it redraws from the server's board.
struct LogCellIntent: AppIntent {
    static var title: LocalizedStringResource = "Log a commitment"
    static var description = IntentDescription("Log one of your Bonflower commitments for a day.")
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
        await WidgetLoader.log(journeyId: journeyId, commitmentId: commitmentId, day: day, status: status,
                               credentials: CredentialStore.load())
        return .result()
    }
}
