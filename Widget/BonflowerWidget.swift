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

struct Entry: TimelineEntry {
    let date: Date
    let result: LoadResult
    /// The empty cell whose choices are showing, if any.
    var selection: CellSelection? = nil
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), result: .summary(.sample)) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        if context.isPreview { return completion(placeholder(in: context)) }
        if let cached = SummaryCache.load() { return completion(Entry(date: Date(), result: .summary(cached), selection: SelectionStore.load())) }
        Task { completion(Entry(date: Date(), result: await WidgetLoader.load(credentials: CredentialStore.load()))) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        Task {
            let now = Date()
            let result = await WidgetLoader.load(credentials: CredentialStore.load(), now: now)
            let selection = SelectionStore.load(now: now)
            var entries = [Entry(date: now, result: result, selection: selection)]
            // Open choices close by themselves after a while.
            if let sel = selection { entries.append(Entry(date: sel.expires, result: result)) }
            // At the phone's midnight, show the new day with nothing logged, without waiting for the network.
            let cal = Calendar.current
            if let midnight = cal.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime),
               case .summary(let s) = result {
                entries.append(Entry(date: midnight, result: .summary(s.rolledOver(to: Day.local(midnight, calendar: cal)))))
            }
            // Ask again in 20 minutes (iOS spaces refreshes out on its own budget); sooner after an error.
            let next: TimeInterval
            switch result {
            case .summary: next = 20 * 60
            case .offline: next = 10 * 60
            case .signedOut, .noChallenge: next = 60 * 60
            }
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(next))))
        }
    }
}

/// Shown instead of a board when there's nothing to draw.
struct Message: View {
    let family: WidgetFamily
    let title: String
    let detail: String

    var body: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "leaf")
        case .accessoryInline:
            Text(title)
        case .accessoryRectangular:
            VStack(alignment: .leading) { Text(title).font(.headline); Text(detail).foregroundStyle(.secondary) }
        default:
            VStack(alignment: .leading, spacing: 4) {
                Text("Bonflower").font(.caption.weight(.semibold)).foregroundStyle(Palette.text2)
                Spacer(minLength: 0)
                Text(title).font(.headline).foregroundStyle(Palette.text)
                Text(detail).font(.caption).foregroundStyle(Palette.text3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// The non-board results, shared by both widgets.
@ViewBuilder func messageFor(_ result: LoadResult, family: WidgetFamily) -> some View {
    switch result {
    case .offline(nil): Message(family: family, title: "Can't reach Bonflower", detail: "Trying again soon.")
    case .signedOut: Message(family: family, title: "Open Bonflower", detail: "Sign in to see today here.")
    case .noChallenge: Message(family: family, title: "No challenge yet", detail: "Join one in Bonflower.")
    default: EmptyView()
    }
}
