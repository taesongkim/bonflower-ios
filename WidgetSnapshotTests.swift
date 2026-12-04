import XCTest
import SwiftUI
import WidgetKit
import BonflowerKit

/// Renders the widgets with made-up data to PNGs (iPhone 14 Pro widget sizes, 3×), so a change to the design can be
/// looked at without a phone. CI publishes them to a snapshots branch. Not a pass/fail comparison.
@MainActor
final class WidgetSnapshotTests: XCTestCase {
    let small = CGSize(width: 158, height: 158)
    let medium = CGSize(width: 338, height: 158)
    let large = CGSize(width: 338, height: 354)
    let rect = CGSize(width: 158, height: 72)

    func render<V: View>(_ v: V, _ size: CGSize, _ name: String, lock: Bool = false) throws {
        let view = v
            .frame(width: size.width, height: size.height)
            .background(lock ? Color(oklchL: 0.27, c: 0.035, h: 250) : Palette.bg)
            .clipShape(RoundedRectangle(cornerRadius: lock ? 14 : 22, style: .continuous))
            .environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: view)
        r.scale = 3
        let img = try XCTUnwrap(r.uiImage, "render \(name)")
        // Kept as test attachments; CI exports them from the result bundle (the simulator can't write to the repo).
        let att = XCTAttachment(image: img)
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }

    /// The six sample drawings from onboarding, as PNGs, handed out round the group so faces show drawings.
    func withDrawings(_ s: TodaySummary) -> TodaySummary {
        let bundle = Bundle(for: WidgetSnapshotTests.self)
        let pngs = ["long", "cap", "curls", "bangs", "spiky", "bun"].compactMap { h -> Data? in
            let url = bundle.url(forResource: "av-\(h)", withExtension: "png") ?? bundle.url(forResource: "av-\(h)", withExtension: "png", subdirectory: "Avatars")
            return url.flatMap { try? Data(contentsOf: $0) }
        }
        var s = s
        guard !pngs.isEmpty else { return s }
        // Every 7th person has no drawing (the plain face), like the canvas.
        s.friends = s.friends.enumerated().map { (i, f) -> TodaySummary.Friend in var f = f; f.avatar = (i + 1) % 7 == 6 ? nil : pngs[i % pngs.count]; return f }
        s.me?.avatar = pngs[0]
        return s
    }

    func ui(_ change: (inout WidgetUI) -> Void) -> WidgetUI {
        var u = WidgetUI(touched: Date())
        change(&u)
        return u
    }

    func today(_ s: TodaySummary, _ family: WidgetFamily, _ u: WidgetUI = WidgetUI()) -> TodayBoard {
        TodayBoard(s: withDrawings(s), family: family, stale: false, ui: u)
    }

    func testToday() throws {
        let three = Samples.me(3, today: [.done, .skip, .open])
        let pick = ui { $0.selection = CellSelection(journeyId: three.journeyId, commitmentId: "r2", day: three.today) }
        let pickPlain = ui { $0.selection = CellSelection(journeyId: three.journeyId, commitmentId: "r1", day: three.today) }
        try render(today(three, .systemMedium), medium, "today-medium-3")
        try render(today(three, .systemMedium, pick), medium, "today-medium-3-choosing-level2")
        var three2 = three
        three2.rows[1].mark = .open
        try render(today(three2, .systemMedium, pickPlain), medium, "today-medium-3-choosing")
        try render(today(three, .systemMedium, ui { $0.todayShowsYesterday = true }), medium, "today-medium-3-yesterday")
        try render(today(Samples.me(3, today: [.done, .fail, .done]), .systemMedium), medium, "today-medium-3-all-logged")
        let finished = Samples.me(3, today: [.done, .fail, .done])
        try render(today(finished, .systemMedium, ui { $0.celebrate = Celebration(day: finished.today, commitmentId: "r3", at: Date(), rows: 3) }),
                   medium, "today-medium-3-day-complete-glow")
        // The sparkle a third of the way through its flight, on the cell just logged Done.
        let colors = CellColors(hue: three.myHue)
        try render(HStack(spacing: 40) {
            ForEach([0.0, 0.3, 0.7], id: \.self) { t in
                CellView(mark: .done, colors: colors, size: 26)
                    .overlay { Sparkle(on: false, seed: Sparkle.hash("r1" + three.today), color: colors.fill, size: 26, frozen: t) }
            }
        }.scaleEffect(2), medium, "sparkle-frames")
        try render(HStack(spacing: 40) {
            CellView(mark: .done, colors: colors, size: 26)
                .overlay { Sparkle(on: true, seed: Sparkle.hash("r1" + three.today), color: colors.fill, size: 26, startFrame: true) }
            CellView(mark: .done, colors: colors, size: 26)
                .overlay { Sparkle(on: true, seed: Sparkle.hash("r1" + three.today), color: colors.fill, size: 26) }
        }.scaleEffect(2), medium, "sparkle-start-and-rest")

        let five = Samples.me(5, today: [.done, .skip, .open, .open, .open])
        try render(today(five, .systemMedium), medium, "today-medium-5")
        try render(today(Samples.me(5, today: [.done, .skip, .done, .fail, .done]), .systemMedium), medium, "today-medium-5-all-logged")
        try render(today(five, .systemMedium, ui { $0.todayShowsYesterday = true }), medium, "today-medium-5-yesterday")

        let eight = Samples.me(8, today: [.done, .skip, .done, .open, .open, .open, .open, .fail])
        try render(today(eight, .systemMedium), medium, "today-medium-8-page1")
        try render(today(eight, .systemMedium, ui { $0.pages["medium"] = 1 }), medium, "today-medium-8-page2")
        try render(today(eight, .systemMedium, ui { $0.todayShowsYesterday = true }), medium, "today-medium-8-yesterday")

        try render(today(three, .systemLarge), large, "today-large-3")
        try render(today(five, .systemLarge), large, "today-large-5")
        try render(today(five, .systemLarge, ui { $0.selection = CellSelection(journeyId: five.journeyId, commitmentId: "r3", day: five.today) }), large, "today-large-5-choosing")
        try render(today(eight, .systemLarge), large, "today-large-8-page1")
        try render(today(eight, .systemLarge, ui { $0.pages["large"] = 1 }), large, "today-large-8-page2")

        try render(today(three, .systemSmall), small, "today-small-3")
        try render(today(three, .systemSmall, pick), small, "today-small-3-choosing")
        try render(today(three, .systemSmall, ui { $0.todayShowsYesterday = true }), small, "today-small-3-yesterday")
        try render(today(five, .systemSmall), small, "today-small-5")
        try render(today(eight, .systemSmall), small, "today-small-8")
        var lobby = three
        lobby.phase = .lobby
        lobby.today = "2026-11-28"
        try render(today(lobby, .systemSmall), small, "today-small-lobby")
        try render(today(five, .accessoryRectangular).foregroundStyle(.white).padding(8), rect, "lock-rectangular-5", lock: true)
    }

    func testFriends() throws {
        let s = withDrawings(Samples.me(3, today: [.done, .skip, .done]))
        try render(FriendsBoard(s: s, family: .systemMedium, style: .rings, stale: false, ui: WidgetUI()), medium, "friends-medium")
        try render(FriendsBoard(s: s, family: .systemLarge, style: .rings, stale: false, ui: WidgetUI()), large, "friends-large-rings")
        try render(FriendsBoard(s: s, family: .systemLarge, style: .bars, stale: false, ui: WidgetUI()), large, "friends-large-bars")
        try render(FriendsBoard(s: s, family: .systemLarge, style: .list, stale: false, ui: WidgetUI()), large, "friends-large-list")
        try render(FriendsBoard(s: s, family: .systemLarge, style: .rings, stale: false, ui: ui { $0.friendsShowYesterday = true }), large, "friends-large-rings-yesterday")
        var few = s
        few.friends = Array(s.friends.prefix(3))
        try render(FriendsBoard(s: few, family: .systemMedium, style: .rings, stale: false, ui: WidgetUI()), medium, "friends-medium-3")
        try render(FriendsBoard(s: few, family: .systemLarge, style: .rings, stale: false, ui: WidgetUI()), large, "friends-large-rings-4")
    }

    /// The states around the edges, as they render now (canvas "Edge cases").
    func testEdgeCases() throws {
        let three = Samples.me(3, today: [.done, .skip, .open])
        var ended = three
        ended.phase = .ended
        try render(today(ended, .systemMedium), medium, "edge-today-medium-ended")
        try render(today(ended, .systemLarge), large, "edge-today-large-ended")
        try render(FriendsBoard(s: withDrawings(ended), family: .systemLarge, style: .rings, stale: false, ui: WidgetUI()), large, "edge-friends-large-ended")
        var lobby = three
        lobby.phase = .lobby
        lobby.startDate = Day.adding(3, to: lobby.today) ?? lobby.today
        try render(today(lobby, .systemMedium), medium, "edge-today-medium-lobby")
        try render(today(lobby, .systemLarge), large, "edge-today-large-lobby")
        var out = three
        out.isOut = true
        out.livesLost = out.livesTotal
        try render(today(out, .systemMedium), medium, "edge-today-medium-out")
        var none = three
        none.rows = []
        try render(today(none, .systemMedium), medium, "edge-today-medium-no-commitments")
        try render(TodayBoard(s: withDrawings(three), family: .systemMedium, stale: true, ui: WidgetUI()), medium, "edge-today-medium-offline-saved")
        try render(FriendsBoard(s: withDrawings(three), family: .systemMedium, style: .rings, stale: true, ui: WidgetUI()), medium, "edge-friends-medium-offline-saved")
        var closed = three
        closed.openDays = [closed.today]
        try render(today(closed, .systemMedium, ui { $0.todayShowsYesterday = true }), medium, "edge-today-medium-yesterday-closed")
        var alone = three
        alone.friends = []
        alone.me = nil
        try render(FriendsBoard(s: alone, family: .systemMedium, style: .rings, stale: false, ui: WidgetUI()), medium, "edge-friends-medium-alone")
        try render(FriendsBoard(s: alone, family: .systemLarge, style: .rings, stale: false, ui: WidgetUI()), large, "edge-friends-large-alone")
        try render(messageFor(.offline(nil), family: .systemMedium), medium, "edge-medium-cant-reach")
        try render(messageFor(.signedOut, family: .systemMedium), medium, "edge-medium-signed-out")
        try render(messageFor(.noChallenge, family: .systemMedium), medium, "edge-medium-no-challenge")
        try render(messageFor(.signedOut, family: .systemLarge), large, "edge-large-signed-out")
    }
}
