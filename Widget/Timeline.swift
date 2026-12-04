import WidgetKit
import SwiftUI
import BonflowerKit

struct Entry: TimelineEntry {
    let date: Date
    let result: LoadResult
    var ui = WidgetUI()
    var style: FriendsStyle = .rings
}

/// Both widgets' timelines. After a tap on the widget (UIStore.isQuick) the saved copy is drawn straight away, with
/// no network; otherwise the board is fetched.
enum Timelines {
    /// `journeyId`: the challenge the widget was set to, or nil to follow the app.
    static func make(now: Date = Date(), style: FriendsStyle = .rings, journeyId: String? = nil) async -> Timeline<Entry> {
        let ui = UIStore.load(now: now)
        let cal = Calendar.current
        let result: LoadResult
        let quick: Bool
        if UIStore.isQuick(now: now), let id = journeyId ?? AutoChallenge.id, let cached = SummaryCache.load(id) {
            result = .summary(cached.rolledOver(to: Day.local(now, calendar: cal)))
            quick = true
        } else {
            result = await WidgetLoader.load(credentials: CredentialStore.load(), journeyId: journeyId, now: now)
            quick = false
            if journeyId == nil, case .summary(let s) = result { AutoChallenge.id = s.journeyId }
        }
        var shown = ui
        shown.celebrate = ui.celebrating(now)
        var entries = [Entry(date: now, result: result, ui: shown, style: style)]
        // The day-complete glow fades on its own: the same look without it, once it has cascaded and held.
        if let c = shown.celebrate {
            var after = shown
            after.celebrate = nil
            entries.append(Entry(date: c.fadeAt, result: result, ui: after, style: style))
        }
        // Open choices, a Yesterday tab or a later page go back to the resting look by themselves.
        if ui.isActive(now) { entries.append(Entry(date: ui.expires, result: result, style: style)) }
        // At the phone's midnight, show the new day with nothing logged, without waiting for the network.
        if let midnight = cal.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime),
           case .summary(let s) = result {
            entries.append(Entry(date: midnight, result: .summary(s.rolledOver(to: Day.local(midnight, calendar: cal))), style: style))
        }
        entries.sort { $0.date < $1.date }
        // After a tap, fetch the real board a couple of minutes later. Otherwise every 20 minutes (iOS spaces
        // refreshes out on its own budget), sooner after an error.
        let next: TimeInterval
        if quick {
            next = 2 * 60
        } else {
            switch result {
            case .summary: next = 20 * 60
            case .offline: next = 10 * 60
            case .signedOut, .noChallenge: next = 60 * 60
            }
        }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(next)))
    }

    static func snapshot(isPreview: Bool, style: FriendsStyle = .rings, journeyId: String? = nil) async -> Entry {
        if isPreview { return Entry(date: Date(), result: .summary(Samples.group), style: style) }
        if let cached = SummaryCache.load(journeyId ?? AutoChallenge.id) { return Entry(date: Date(), result: .summary(cached), ui: UIStore.load(), style: style) }
        return Entry(date: Date(), result: await WidgetLoader.load(credentials: CredentialStore.load(), journeyId: journeyId), style: style)
    }
}

/// Today and Friends (Medium): Edit Widget picks the challenge.
struct TodayProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), result: .summary(.sample)) }

    func snapshot(for configuration: ChallengeConfig, in context: Context) async -> Entry {
        await Timelines.snapshot(isPreview: context.isPreview, journeyId: configuration.challenge?.id)
    }

    func timeline(for configuration: ChallengeConfig, in context: Context) async -> Timeline<Entry> {
        await Timelines.make(journeyId: configuration.challenge?.id)
    }
}

/// Whole group: Edit Widget picks the style and the challenge.
struct FriendsProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), result: .summary(Samples.group)) }

    func snapshot(for configuration: FriendsConfig, in context: Context) async -> Entry {
        await Timelines.snapshot(isPreview: context.isPreview, style: configuration.style, journeyId: configuration.challenge?.id)
    }

    func timeline(for configuration: FriendsConfig, in context: Context) async -> Timeline<Entry> {
        await Timelines.make(style: configuration.style, journeyId: configuration.challenge?.id)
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
            .padding(16)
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
