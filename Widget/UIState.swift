import Foundation
import BonflowerKit

/// What the person is doing on the widget right now: which empty cell's choices are open, whether a widget shows
/// yesterday, and which page of commitments is showing. Lives only in the widget extension (its own UserDefaults),
/// since only the widget's buttons change it. Everything goes back to the resting look two minutes after the last tap.
struct WidgetUI: Codable, Equatable {
    var selection: CellSelection? = nil
    var todayShowsYesterday = false
    var friendsShowYesterday = false
    /// Page index per widget size ("medium", "large").
    var pages: [String: Int] = [:]
    var touched: Date = .distantPast
    /// The day that was just completed from the widget, for the board's day-complete glow.
    var celebrate: Celebration? = nil

    static let lifetime: TimeInterval = 120
    var expires: Date { touched.addingTimeInterval(Self.lifetime) }
    func isActive(_ now: Date) -> Bool { expires > now && self != WidgetUI(touched: touched) }

    func page(_ family: String) -> Int { pages[family] ?? 0 }

    /// The glow still showing at `now` (it is dropped once its fade has started, so a later reload can't replay it).
    func celebrating(_ now: Date) -> Celebration? {
        guard let c = celebrate, now < c.fadeAt else { return nil }
        return c
    }
}

/// A day completed from the widget: which day, the cell that completed it, and when.
struct Celebration: Codable, Equatable {
    var day: String
    var commitmentId: String
    var at: Date
    /// Rows on that day, for how long the cascade runs.
    var rows: Int

    /// When the whole glow has played out (hold, fade, and the cascade to the last row), so dropping it then cuts nothing.
    var fadeAt: Date { at.addingTimeInterval(0.34 + Motion.glowFade + Double(max(0, rows - 1)) * Motion.glowStep + 0.3) }
}

enum UIStore {
    private static let key = "widget.ui"
    private static let quickKey = "widget.quickUntil"
    private static var defaults: UserDefaults { .standard }

    static func load(now: Date = Date()) -> WidgetUI {
        guard let data = defaults.data(forKey: key),
              let ui = try? JSONDecoder().decode(WidgetUI.self, from: data), ui.expires > now else { return WidgetUI() }
        return ui
    }

    /// Changes the state and marks a tap: the reload that follows draws from the saved copy instead of the network.
    static func update(_ change: (inout WidgetUI) -> Void) {
        var ui = load()
        change(&ui)
        ui.touched = Date()
        if let data = try? JSONEncoder().encode(ui) { defaults.set(data, forKey: key) }
        markQuick()
    }

    /// For the next few seconds, reloads draw from the saved copy (a tap shouldn't wait on the network).
    static func markQuick(for seconds: TimeInterval = 20) {
        defaults.set(Date().addingTimeInterval(seconds).timeIntervalSince1970, forKey: quickKey)
        defaults.set(Date().timeIntervalSince1970, forKey: quickKey + ".since")
    }

    /// Quick unless the app was used since the last tap: then the board may have changed there (a cell cleared, a
    /// status changed), so the redraw fetches it.
    static func isQuick(now: Date = Date()) -> Bool {
        guard defaults.double(forKey: quickKey) > now.timeIntervalSince1970 else { return false }
        if let used = AppActivity.lastUsed, used.timeIntervalSince1970 > defaults.double(forKey: quickKey + ".since") { return false }
        return true
    }
}
