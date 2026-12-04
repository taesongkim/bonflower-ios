import XCTest
import SwiftUI
import BonflowerKit

/// Renders the widgets with sample data to PNGs (iPhone 14 Pro widget sizes, 3×), so a change to the design can be
/// looked at without a phone. CI uploads them as the "widget-snapshots" artifact. Not a pass/fail comparison.
@MainActor
final class WidgetSnapshotTests: XCTestCase {
    let small = CGSize(width: 170, height: 170)
    let medium = CGSize(width: 364, height: 170)
    let large = CGSize(width: 364, height: 382)

    func render<V: View>(_ v: V, _ size: CGSize, _ name: String) throws {
        let view = v
            .padding(16)
            .frame(width: size.width, height: size.height)
            .background(Palette.bg)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .environment(\.colorScheme, .dark)
        let r = ImageRenderer(content: view)
        r.scale = 3
        let img = try XCTUnwrap(r.uiImage, "render \(name)")
        let data = try XCTUnwrap(img.pngData())
        let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] ?? NSTemporaryDirectory()
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        let att = XCTAttachment(image: img)
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }

    func testWidgets() throws {
        let s = TodaySummary.sample
        let pick = CellSelection(journeyId: s.journeyId, commitmentId: "c", day: s.today)
        try render(TodayBoard(s: s, family: .systemSmall, stale: false, selection: nil), small, "today-small")
        try render(TodayBoard(s: s, family: .systemSmall, stale: false, selection: pick), small, "today-small-choosing")
        try render(TodayBoard(s: s, family: .systemMedium, stale: false, selection: nil), medium, "today-medium")
        try render(TodayBoard(s: s, family: .systemMedium, stale: false, selection: pick), medium, "today-medium-choosing")
        try render(TodayBoard(s: s, family: .systemLarge, stale: false, selection: nil), large, "today-large")
        try render(FriendsList(s: s, family: .systemMedium, stale: false), medium, "friends-medium")
        try render(FriendsList(s: s, family: .systemLarge, stale: false), large, "friends-large")
        var lobby = s
        lobby.phase = .lobby
        lobby.today = "2026-11-28"
        try render(TodayBoard(s: lobby, family: .systemSmall, stale: false, selection: nil), small, "today-small-lobby")
    }
}
