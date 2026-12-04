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
        StaticConfiguration(kind: "today", provider: TodayProvider()) { entry in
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

/// Your group at a glance: the four most recently active, then +N. It has no options (Justin, Dec 4: options that
/// don't change the widget shouldn't be there), so it's its own widget with a plain configuration.
struct FriendsMediumWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "friends.medium", provider: TodayProvider()) { entry in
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
