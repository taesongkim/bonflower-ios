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

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.14, style: .continuous)
        ZStack {
            switch mark {
            case .done:
                shape.fill(colors.fill)
                Glyph.check.stroke(colors.glyph, style: StrokeStyle(lineWidth: size * 0.5 * 2.4 / 16, lineCap: .round, lineJoin: .round))
                    .frame(width: size * 0.5, height: size * 0.5)
            case .skip:
                shape.fill(colors.fill)
            case .fail:
                shape.fill(colors.failFill)
                Glyph.cross.stroke(colors.fill, style: StrokeStyle(lineWidth: size * 0.5 * 2.4 / 16, lineCap: .round))
                    .frame(width: size * 0.5, height: size * 0.5)
            case .open:
                if open {
                    shape.fill(Palette.card)
                    shape.strokeBorder(Palette.line2, lineWidth: max(1, size * 1.5 / 22))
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
        case .done: return "Done"
        case .skip: return "Skipped"
        case .fail: return "Didn't happen"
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

/// A player's face: their drawing when it's an image, else their initial on their color.
struct Face: View {
    let name: String
    let hue: Int?
    let avatar: Data?
    var size: CGFloat = 24

    var body: some View {
        let c = Color.player(hue)
        ZStack {
            if let data = avatar, let img = UIImage(data: data) {
                Circle().fill(c.opacity(0.18))
                Image(uiImage: img).resizable().scaledToFit().clipShape(Circle())
            } else {
                Circle().fill(c.opacity(0.22))
                Text(String(name.prefix(1)).uppercased())
                    .font(.system(size: size * 0.45, weight: .bold, design: .rounded))
                    .foregroundStyle(c)
            }
        }
        .overlay(Circle().strokeBorder(c, lineWidth: 1.25))
        .frame(width: size, height: size)
    }
}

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
}
