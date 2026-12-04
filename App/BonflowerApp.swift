import SwiftUI
import WidgetKit
import BonflowerKit

/// The host app: bonflower.com, full screen, in a web view. Its one native job for now is handing the web app's
/// sign-in to the widget (TokenBridge) and nudging the widget to refresh when you leave the app.
@main
struct BonflowerApp: App {
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            WebScreen()
                .ignoresSafeArea()
                .background(Palette.bg)
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase) { _, now in
            // You likely just logged something: the widget shows it as soon as you're back on the home screen.
            if now == .background || now == .inactive {
                AppActivity.markUsed()   // the widget's next redraw fetches the board instead of its saved copy
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}
