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

    static let lifetime: TimeInterval = 120
    var expires: Date { touched.addingTimeInterval(Self.lifetime) }
    func isActive(_ now: Date) -> Bool { expires > now && self != WidgetUI(touched: touched) }

    func page(_ family: String) -> Int { pages[family] ?? 0 }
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
    }

    static func isQuick(now: Date = Date()) -> Bool {
        defaults.double(forKey: quickKey) > now.timeIntervalSince1970
    }
}
