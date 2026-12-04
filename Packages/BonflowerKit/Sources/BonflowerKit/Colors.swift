import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif

/// OKLCH → sRGB, so player colors match the web app exactly (grid.js hueColor: `oklch(.66 .11 h)`) and the neutrals
/// match tokens.css's dark theme (warm gray, neutral hue 95).
public enum OKLCH {
    public typealias Lab = (l: Double, a: Double, b: Double)

    public static func lab(l: Double, c: Double, h: Double) -> Lab {
        let hr = h * .pi / 180
        return (l, c * cos(hr), c * sin(hr))
    }

    /// CSS color-mix(in oklab, x, y p%): p is y's share.
    public static func mix(_ x: Lab, _ y: Lab, _ p: Double) -> Lab {
        (x.l + (y.l - x.l) * p, x.a + (y.a - x.a) * p, x.b + (y.b - x.b) * p)
    }

    /// sRGB components 0…1, clamped.
    public static func rgb(l: Double, c: Double, h: Double) -> (r: Double, g: Double, b: Double) {
        let v = lab(l: l, c: c, h: h)
        return rgb(v)
    }

    public static func rgb(_ v: Lab) -> (r: Double, g: Double, b: Double) {
        let l = v.l, a = v.a, b = v.b
        let l_ = l + 0.3963377774 * a + 0.2158037573 * b
        let m_ = l - 0.1055613458 * a - 0.0638541728 * b
        let s_ = l - 0.0894841775 * a - 1.2914855480 * b
        let L = l_ * l_ * l_, M = m_ * m_ * m_, S = s_ * s_ * s_
        let r = 4.0767416621 * L - 3.3077115913 * M + 0.2309699292 * S
        let g = -1.2684380046 * L + 2.6097574011 * M - 0.3413193965 * S
        let bl = -0.0041960863 * L - 0.7034186147 * M + 1.7076147010 * S
        func gamma(_ x: Double) -> Double {
            let v = x <= 0.0031308 ? 12.92 * x : 1.055 * pow(x, 1 / 2.4) - 0.055
            return min(1, max(0, v))
        }
        return (gamma(r), gamma(g), gamma(bl))
    }
}

#if canImport(SwiftUI)
public extension Color {
    init(lab v: OKLCH.Lab, opacity: Double = 1) {
        let c = OKLCH.rgb(v)
        self.init(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: opacity)
    }

    init(oklchL l: Double, c: Double, h: Double, opacity: Double = 1) {
        let v = OKLCH.rgb(l: l, c: c, h: h)
        self.init(.sRGB, red: v.r, green: v.g, blue: v.b, opacity: opacity)
    }

    /// A player's color, as on the board. Gray when they haven't picked one.
    static func player(_ hue: Int?) -> Color {
        guard let h = hue else { return Palette.text2 }
        return Color(oklchL: 0.66, c: 0.11, h: Double(h))
    }
}

/// A board cell's colors for one player (board.css .cell, dark theme).
public struct CellColors: Sendable {
    /// --d: the player's color. Done and skip cells are filled with it.
    public let fill: Color
    /// --ds: the glyph on a filled cell (the color pushed toward near-black, 52%).
    public let glyph: Color
    /// A Fail cell's background: half the color over the card (--x-bg 50%). Its × is drawn in `fill`.
    public let failFill: Color

    public init(hue: Int?) {
        let d: OKLCH.Lab = hue.map { OKLCH.lab(l: 0.66, c: 0.11, h: Double($0)) } ?? OKLCH.lab(l: 0.770, c: 0.012, h: Palette.nh)
        let dark = OKLCH.lab(l: 0.18, c: 0.02, h: Palette.nh)
        let card = OKLCH.lab(l: 0.235, c: 0.004, h: Palette.nh)
        fill = Color(lab: d)
        glyph = Color(lab: OKLCH.mix(d, dark, 0.52))
        failFill = Color(lab: OKLCH.mix(d, card, 0.50))
    }
}

/// The app's dark theme (tokens.css). Dark is the default for everyone, so the widget is always dark.
public enum Palette {
    public static let nh = 95.0
    public static let bg = Color(oklchL: 0.190, c: 0.003, h: nh)
    public static let card = Color(oklchL: 0.235, c: 0.004, h: nh)
    public static let soft = Color(oklchL: 0.270, c: 0.004, h: nh)
    public static let text = Color(oklchL: 0.950, c: 0.008, h: nh)    // --ink
    public static let text2 = Color(oklchL: 0.770, c: 0.012, h: nh)   // --ink2
    public static let text3 = Color(oklchL: 0.680, c: 0.010, h: nh)   // --ink3
    /// --line2: the ring around an open cell.
    public static let line2 = Color(oklchL: 0.950, c: 0.008, h: nh, opacity: 0.20)
    /// The unfilled part of a progress segment or ring (oklch .32 .004 95).
    public static let track = Color(oklchL: 0.320, c: 0.004, h: nh)
    /// A faint divider (ink at 10%).
    public static let rule = Color(oklchL: 0.950, c: 0.008, h: nh, opacity: 0.10)
}

public extension Color {
    /// The disc behind a face (base.css .av): color-mix(in oklab, player 22%, card).
    static func faceDisc(_ hue: Int?) -> Color {
        let card = OKLCH.lab(l: 0.235, c: 0.004, h: Palette.nh)
        let p = hue.map { OKLCH.lab(l: 0.66, c: 0.11, h: Double($0)) } ?? OKLCH.lab(l: 0.770, c: 0.012, h: Palette.nh)
        return Color(lab: OKLCH.mix(card, p, 0.22))
    }

    /// A drawing's ink as dark mode shows it: pad.js draws in oklch(.45 .11 h), and base.css lifts the image with
    /// brightness(1.8) on the dark disc.
    static func faceInk(_ hue: Int?) -> Color {
        let v = OKLCH.rgb(l: 0.45, c: hue == nil ? 0.01 : 0.11, h: Double(hue ?? Int(Palette.nh)))
        return Color(.sRGB, red: min(1, v.r * 1.8), green: min(1, v.g * 1.8), blue: min(1, v.b * 1.8))
    }
}
#endif
