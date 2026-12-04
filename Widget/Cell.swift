import SwiftUI
import BonflowerKit

/// One board cell, drawn the way board.css draws it: a rounded square (radius 14% of its size), filled in the
/// player's color for done (with a check) and skip (no glyph), half-tinted with an × for didn't happen, and an empty
/// card with a faint ring while it's open. A closed day with nothing logged is a dim blank.
struct CellView: View {
    let mark: TodaySummary.Mark
    let colors: CellColors
    var size: CGFloat = 22
    /// Open for logging (the ring), as opposed to a closed blank day.
    var open: Bool = true
    /// The check and × (off for the tiny cells in a strip).
    var glyphs: Bool = true
    /// Stroke weight of the glyph on its 16-unit grid (grid.js uses 2.4; tiny chip cells read better at 3).
    var glyphWeight: CGFloat = 2.4

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
        ZStack {
            switch mark {
            case .done:
                shape.fill(colors.fill)
                if glyphs {
                    Glyph.check.stroke(colors.glyph, style: StrokeStyle(lineWidth: size * 0.5 * glyphWeight / 16, lineCap: .round, lineJoin: .round))
                        .frame(width: size * 0.5, height: size * 0.5)
                }
            case .skip:
                shape.fill(colors.fill)
            case .fail:
                shape.fill(colors.failFill)
                if glyphs {
                    Glyph.cross.stroke(colors.fill, style: StrokeStyle(lineWidth: size * 0.5 * glyphWeight / 16, lineCap: .round))
                        .frame(width: size * 0.5, height: size * 0.5)
                }
            case .open:
                if open {
                    shape.fill(Palette.card)
                    shape.strokeBorder(Palette.line2, lineWidth: min(1.5, max(1, size * 1.5 / 22)))
                } else {
                    shape.fill(Palette.soft.opacity(0.55))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(Self.say(mark))
    }

    static func say(_ m: TodaySummary.Mark) -> String {
        switch m {
        // copy.js COPY.status / say (the general set, Nov 29): Success, Skip, Fail.
        case .done: return "Success"
        case .skip: return "Skip"
        case .fail: return "Fail"
        case .open: return "Not logged"
        }
    }
}

/// grid.js ICON.done (M3.5 8.5l3 3 6-7) and ICON.fail (M5 5l6 6M11 5l-6 6), on their 16-unit grid.
enum Glyph: Shape {
    case check, cross

    func path(in r: CGRect) -> Path {
        let k = r.width / 16
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * k, y: r.minY + y * k) }
        var path = Path()
        switch self {
        case .check:
            path.move(to: p(3.5, 8.5)); path.addLine(to: p(6.5, 11.5)); path.addLine(to: p(12.5, 4.5))
        case .cross:
            path.move(to: p(5, 5)); path.addLine(to: p(11, 11))
            path.move(to: p(11, 5)); path.addLine(to: p(5, 11))
        }
        return path
    }
}

/// A commitment's tag: its icon in the player's color, or its letters when it has none (the board's icon tag).
struct CommitmentTag: View {
    let icon: String?
    let code: String?
    let color: Color
    var size: CGFloat = 14

    var body: some View {
        Group {
            if let icon, UIImage(named: "ic-\(icon)", in: widgetBundle, with: nil) != nil {
                Image("ic-\(icon)", bundle: widgetBundle).renderingMode(.template).resizable().scaledToFit()
            } else {
                Text(code ?? "•")
                    .font(.system(size: size * 0.62, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(color)
        .frame(width: size, height: size)
    }
}

/// The bundle holding Icons.xcassets: the widget extension, or the snapshot test bundle.
private final class BundleToken {}
let widgetBundle = Bundle(for: BundleToken.self)

/// The board's date header for one day: two-letter weekday over the day number, today in full ink.
struct DayHeader: View {
    let day: String
    let isToday: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(Self.weekday(day)).font(.system(size: 9, weight: .medium))
            Text(String(Int(day.suffix(2)) ?? 0)).font(.system(size: 11, weight: .bold))
        }
        .foregroundStyle(isToday ? Palette.text : Palette.text3)
    }

    static func weekday(_ day: String) -> String {
        guard let d = Day.date(day) else { return "" }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"][cal.component(.weekday, from: d) - 1]
    }

    /// "Fri", "Sat".
    static func weekdayLong(_ day: String) -> String {
        guard let d = Day.date(day) else { return "" }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][cal.component(.weekday, from: d) - 1]
    }
}

/// A cell that changes the way the board's do (board.css .cell.pop, sparkle.js) when its status changes between two
/// widget entries: Done pops (.86 → 1.13 → 1, 410ms) and sparkles, Skip pops, Didn't happen settles (.94 → 1, 180ms,
/// no overshoot). A cell that loads already logged stays still, as on the board. Used for friends' cells too: on the
/// board a friend's check-in pops and sparkles live.
struct LiveCell: View {
    let mark: TodaySummary.Mark
    let colors: CellColors
    var size: CGFloat = 22
    var open: Bool = true
    var glyphWeight: CGFloat = 2.4
    /// The cell's commitment and day, for its own sparkle pattern.
    let key: String

    var body: some View {
        ZStack {
            CellView(mark: mark, colors: colors, size: size, open: open, glyphWeight: glyphWeight)
                .id(mark)
                .transition(mark == .open ? .identity : .asymmetric(
                    insertion: AnyTransition.scale(scale: mark == .fail ? 0.94 : 0.86).animation(mark == .fail ? Motion.popFail : Motion.pop),
                    removal: .identity))
        }
        .frame(width: size, height: size)
        .overlay { Sparkle(on: mark == .done, seed: Sparkle.hash(key), color: colors.fill, size: size) }
    }
}
