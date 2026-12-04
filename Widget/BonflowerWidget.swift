import WidgetKit
import SwiftUI
import BonflowerKit

@main
struct BonflowerWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        FriendsMediumWidget()
        FriendsWidget()
    }
}

/// One row per commitment, tap an empty cell to log it. Large adds your friends.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "today", intent: ChallengeConfig.self, provider: TodayProvider()) { entry in
            TodayView(entry: entry)
                .containerBackground(Palette.bg, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("Log today and yesterday right from your Home Screen.")
        // Small is retired for now (Justin, Dec 4); its layout stays in TodayView for later.
        .supportedFamilies([.systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

/// Your group at a glance: the four who checked in most recently, then +N. Its only option is the challenge (Justin,
/// Dec 4: options that don't change the widget shouldn't be there).
struct FriendsMediumWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "friends.medium", intent: ChallengeConfig.self, provider: TodayProvider()) { entry in
            FriendsView(entry: entry)
                .containerBackground(Palette.bg, for: .widget)
        }
        .configurationDisplayName("Friends")
        .description("Who's done for the day, at a glance.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

/// The whole group, Large only: rings, bars or a list, chosen in Edit Widget.
struct FriendsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "friends", intent: FriendsConfig.self, provider: FriendsProvider()) { entry in
            FriendsView(entry: entry)
                .containerBackground(Palette.bg, for: .widget)
        }
        .configurationDisplayName("Whole group")
        .description("Everyone in your challenge, as rings, bars or a list.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}
