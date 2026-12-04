import WidgetKit
import SwiftUI
import BonflowerKit

@main
struct BonflowerWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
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

/// Your group: faces, and how far along everyone is today. Large shows the whole group (rings or bars) or a list.
struct FriendsWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "friends", intent: FriendsConfig.self, provider: FriendsProvider()) { entry in
            FriendsView(entry: entry)
                .containerBackground(Palette.bg, for: .widget)
        }
        .configurationDisplayName("Friends")
        .description("Who's done for the day, at a glance.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}
