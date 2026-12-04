import AppIntents
import WidgetKit
import BonflowerKit

/// A challenge you're in, for Edit Widget › Challenge. Left empty, a widget follows the challenge open in the app
/// (live first), as before.
struct ChallengeEntity: AppEntity {
    let id: String
    let name: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Challenge"
    static var defaultQuery = ChallengeQuery()
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ChallengeQuery: EntityQuery {
    func all() async -> [ChallengeEntity] {
        await WidgetLoader.challenges(credentials: CredentialStore.load()).map { ChallengeEntity(id: $0.id, name: $0.name) }
    }

    func entities(for identifiers: [ChallengeEntity.ID]) async throws -> [ChallengeEntity] {
        let known = await all()
        return identifiers.map { id in known.first { $0.id == id } ?? ChallengeEntity(id: id, name: "Challenge") }
    }

    func suggestedEntities() async throws -> [ChallengeEntity] { await all() }
}

/// The Today and Friends widgets' one option: which challenge.
struct ChallengeConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Challenge"
    static var description = IntentDescription("Choose the challenge this widget shows. Leave it empty to follow the one open in Bonflower.")

    @Parameter(title: "Challenge") var challenge: ChallengeEntity?

    init() {}
}

/// Which challenge the "follow the app" widgets showed last, so their quick redraws after a tap use its saved copy.
enum AutoChallenge {
    private static let key = "widget.autoJourney"
    static var id: String? {
        get { UserDefaults.standard.string(forKey: key) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
