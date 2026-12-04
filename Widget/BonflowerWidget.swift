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

/// Your rows for yesterday and today, tap a cell to log it. Large adds your friends.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: Provider()) { entry in
            TodayView(entry: entry)
                .containerBackground(Palette.bg, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("Log today and yesterday right from your Home Screen.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

/// Who was active lately, and their cells for today.
struct FriendsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "friends", provider: Provider()) { entry in
            FriendsView(entry: entry)
                .containerBackground(Palette.bg, for: .widget)
        }
        .configurationDisplayName("Friends")
        .description("Your friends' latest activity and their day so far.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
