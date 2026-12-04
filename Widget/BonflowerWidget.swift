import WidgetKit
import SwiftUI
import BonflowerKit

@main
struct BonflowerWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "today", provider: Provider()) { entry in
            TodayView(entry: entry)
                .containerBackground(Palette.bg, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("Your commitments today, your lives, and which friends have logged.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let result: LoadResult
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), result: .summary(.sample)) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        if context.isPreview { return completion(placeholder(in: context)) }
        if let cached = SummaryCache.load() { return completion(Entry(date: Date(), result: .summary(cached))) }
        Task { completion(Entry(date: Date(), result: await WidgetLoader.load(credentials: CredentialStore.load()))) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            let now = Date()
            let result = await WidgetLoader.load(credentials: CredentialStore.load(), now: now)
            var entries = [Entry(date: now, result: result)]
            // At the phone's midnight, show the new day with nothing logged, without waiting for the network.
            let cal = Calendar.current
            if let midnight = cal.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime),
               case .summary(let s) = result {
                entries.append(Entry(date: midnight, result: .summary(s.rolledOver(to: Day.local(midnight, calendar: cal)))))
            }
            // Ask again in 30 minutes (iOS spaces refreshes out on its own budget); sooner after an error.
            let next: TimeInterval
            switch result {
            case .summary: next = 30 * 60
            case .offline: next = 10 * 60
            case .signedOut, .noChallenge: next = 60 * 60
            }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(next))))
        }
    }
}
