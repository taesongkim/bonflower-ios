import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif

/// OKLCH → sRGB, so player colors match the web app exactly (grid.js hueColor: `oklch(.66 .11 h)`) and the neutrals
/// match tokens.css's dark theme (warm gray, neutral hue 95).
public enum OKLCH {
    /// sRGB components 0…1, clamped.
    public static func rgb(l: Double, c: Double, h: Double) -> (r: Double, g: Double, b: Double) {
        let hr = h * .pi / 180
        let a = c * cos(hr), b = c * sin(hr)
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

/// The app's dark theme (tokens.css). Dark is the default for everyone, so the widget is always dark.
public enum Palette {
    static let nh = 95.0
    public static let bg = Color(oklchL: 0.190, c: 0.003, h: nh)
    public static let card = Color(oklchL: 0.235, c: 0.004, h: nh)
    public static let soft = Color(oklchL: 0.270, c: 0.004, h: nh)
    public static let text = Color(oklchL: 0.950, c: 0.008, h: nh)    // --ink
    public static let text2 = Color(oklchL: 0.770, c: 0.012, h: nh)   // --ink2
    public static let text3 = Color(oklchL: 0.680, c: 0.010, h: nh)   // --ink3
}
#endif
