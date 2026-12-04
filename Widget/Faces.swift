import SwiftUI
import UIKit
import BonflowerKit

/// A person's face, the way the board draws it (base.css .av): a disc tinted 22% with their color, and their drawing
/// on top, lifted for dark mode. With no drawing, the board's plain face (grid.js face()) in their color. No letters.
struct Face: View {
    let hue: Int?
    let avatar: Data?
    var size: CGFloat = 32

    init(_ p: TodaySummary.Friend, size: CGFloat = 32) {
        self.hue = p.hue
        self.avatar = p.avatar
        self.size = size
    }

    var body: some View {
        ZStack {
            Circle().fill(Color.faceDisc(hue))
            if let data = avatar, let img = UIImage(data: data) {
                // Drawings are one shade (pad.js), so the image's shape is drawn in the lifted ink.
                Image(uiImage: img).renderingMode(.template).resizable().interpolation(.high).scaledToFit()
                    .foregroundStyle(Color.faceInk(hue))
            } else {
                PlainFace()
                    .stroke(Color.player(hue), style: StrokeStyle(lineWidth: size * 0.83 * 1.6 / 24, lineCap: .round, lineJoin: .round))
                    .frame(width: size * 0.83, height: size * 0.83)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

/// grid.js face(): a head, two eyes, a smile and shoulders, on a 24-unit grid.
struct PlainFace: Shape {
    func path(in r: CGRect) -> Path {
        let k = r.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * k, y: r.minY + y * k) }
        var path = Path()
        path.addEllipse(in: CGRect(x: r.minX + (12 - 5.2) * k, y: r.minY + (10 - 5.2) * k, width: 10.4 * k, height: 10.4 * k))
        path.move(to: p(10, 9.4)); path.addLine(to: p(10.01, 9.4))
        path.move(to: p(14, 9.4)); path.addLine(to: p(14.01, 9.4))
        path.move(to: p(10.2, 12)); path.addCurve(to: p(13.8, 12), control1: p(11.2, 12.8), control2: p(12.8, 12.8))
        path.move(to: p(5, 21)); path.addCurve(to: p(12, 16), control1: p(6.4, 17.6), control2: p(9, 16))
        path.addCurve(to: p(19, 21), control1: p(15, 16), control2: p(17.6, 17.6))
        return path
    }
}

/// The tuning Justin set on the design canvas (Dec 4): a soft two-layer glow on finished people, and everyone who
/// isn't finished at 40%.
enum GroupLook {
    static let dim = 0.4
    static let glowSize: CGFloat = 2
    /// Glow strength under the bars, and around the rings.
    static let barGlow = 0.45
    static let ringGlow = 0.85
    static let ringWidth: CGFloat = 1.5
    /// Degrees between ring segments (round ends).
    static let ringGap = 12.0
}

/// Bonflower's motion (tokens.css, board.css, dayfx.js), for the widget's own transitions.
enum Motion {
    /// --ease-out: cubic-bezier(.2,.8,.2,1).
    static func easeOut(_ d: Double) -> Animation { .timingCurve(0.2, 0.8, 0.2, 1, duration: d) }
    /// --slide (150ms): pages, the day switch, the strip's outline, the segmented highlight.
    static let slide = easeOut(0.15)
    /// --t-fast (100ms): small state changes (title out, the open cell's ring).
    static let fast = easeOut(0.1)
    /// The choices coming in (between --t and --t-medium).
    static let chips = easeOut(0.16)
    /// board.css pop: .86 → 1.13 → 1 over 410ms (a spring with the same overshoot and length).
    static let pop = Animation.spring(duration: 0.41, bounce: 0.45)
    /// A "didn't happen" cell settles from .94 without overshoot, 180ms.
    static let popFail = easeOut(0.18)
    /// dayfx.js: 75ms a row away from the cell that finished the day; travel in 100ms, fade 870ms.
    static let glowStep = 0.075
    static let glowIn = 0.1
    static let glowFade = 0.87
    /// The glow in one curve: bright for about the hold (340ms), then fading out (the slow start of an ease-in).
    static let glowHoldFade = Animation.timingCurve(0.8, 0, 0.9, 0.4, duration: 0.34 + glowFade)
}

/// Opacity as a transition state (the glow and the sparkle rest at 0 and play only as they're inserted).
struct Fade: ViewModifier {
    let opacity: Double
    func body(content: Content) -> some View { content.opacity(opacity) }
}

extension View {
    /// CSS drop-shadow(0 0 1px c) drop-shadow(0 0 2px c) with c at `strength`, when `on`.
    @ViewBuilder func glow(_ color: Color, strength: Double, on: Bool) -> some View {
        if on {
            self.compositingGroup()
                .shadow(color: color.opacity(strength), radius: GroupLook.glowSize / 2)
                .shadow(color: color.opacity(strength), radius: GroupLook.glowSize)
        } else {
            self
        }
    }
}

/// One segment per commitment, filling left to right in the person's color as they log (any status counts).
struct SegmentBar: View {
    let marks: [TodaySummary.Mark]
    let color: Color
    var width: CGFloat = 30

    var body: some View {
        let k = marks.filter { $0 != .open }.count
        let n = max(1, marks.count)
        HStack(spacing: 2) {
            ForEach(0..<n, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1).fill(i < k ? color : Palette.track)
            }
        }
        .frame(width: width, height: 3)
        .glow(color, strength: GroupLook.barGlow, on: !marks.isEmpty && k == marks.count)
    }
}

/// The same segments as arcs around the face, starting at the top and going clockwise.
struct SegmentRing: View {
    let marks: [TodaySummary.Mark]
    let color: Color
    var diameter: CGFloat = 40

    var body: some View {
        let k = marks.filter { $0 != .open }.count
        let n = max(1, marks.count)
        let gap = n > 1 ? GroupLook.ringGap : 0
        let len = 360 / Double(n) - gap
        ZStack {
            ForEach(0..<n, id: \.self) { j in
                Circle()
                    .trim(from: 0, to: len / 360)
                    .stroke(j < k ? color : Palette.track, style: StrokeStyle(lineWidth: GroupLook.ringWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90 + Double(j) * 360 / Double(n) + gap / 2))
            }
        }
        .frame(width: diameter, height: diameter)
        .glow(color, strength: GroupLook.ringGlow, on: !marks.isEmpty && k == marks.count)
    }
}

/// How long ago someone was active, short enough for a column: "now", "10m", "1hr", "yesterday", "3d".
func shortAgo(_ at: Date?, now: Date = Date()) -> String {
    guard let at else { return "–" }
    let m = Int(now.timeIntervalSince(at) / 60)
    if m < 2 { return "now" }
    if m < 60 { return "\(m)m" }
    if m < 60 * 24 { return "\(m / 60)hr" }
    if m < 60 * 48 { return "yesterday" }
    return "\(m / (60 * 24))d"
}

/// The list's longer form: "now", "10m ago", "1hr ago", "yesterday", "3d ago".
func agoText(_ at: Date?, now: Date = Date()) -> String {
    let t = shortAgo(at, now: now)
    return ["now", "yesterday", "–"].contains(t) ? t : t + " ago"
}

/// The board's sparkle (sparkle.js, Justin's tuning from Oct 27): when a cell is logged Done, eleven dots in the
/// cell's color burst out from just past its edge and fade. Each cell has its own seeded pattern, like the board.
/// The dots only appear as `on` turns true between two widget entries, so a log from the widget sparkles and a
/// board that simply loads with Done cells doesn't.
struct Sparkle: View {
    let on: Bool
    let seed: UInt32
    let color: Color
    let size: CGFloat
    /// Snapshots only: draw the dots part way along their flight (0 = at the edge), with no animation.
    var frozen: CGFloat? = nil
    /// Snapshots only: the real dots as the insertion starts (checks the transition's anchor puts them on the ring).
    var startFrame = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // The board's tuning, scaled up a little: on a widget the board's 3px dots over 450ms barely register.
    static let count = 11, travel: CGFloat = 8, offset: CGFloat = 6, dot: CGFloat = 4.5
    static let sizeVar = 0.35, brightVar = 0.5, jitter = 16.0, baseSeed: UInt32 = 23
    /// How far past a cell's edge the burst reaches (offset + travel + half the biggest dot, rounded up).
    static let reach: CGFloat = 18
    /// A dot's resting scale: effectively gone.
    static let rest: CGFloat = 0.01

    /// grid.js hash(): FNV-1a over the characters.
    static func hash(_ s: String) -> UInt32 {
        var h: UInt32 = 2166136261
        for u in s.unicodeScalars { h = (h ^ u.value) &* 16777619 }
        return h
    }

    struct Dot: Identifiable { let id: Int; let start: CGSize; let end: CGSize; let d: CGFloat; let color: Color }

    var dots: [Dot] {
        var a = seed &+ Self.baseSeed
        func rand() -> Double {   // mulberry32, as sparkle.js
            a = a &+ 0x6d2b79f5
            var t = (a ^ (a >> 15)) &* (1 | a)
            t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
            return Double(t ^ (t >> 14)) / 4294967296
        }
        let r0 = size / 2 + Self.offset
        return (0..<Self.count).map { k in
            let ang = Double(k) / Double(Self.count) * 2 * .pi + 0.3 + (rand() - 0.5) * 2 * Self.jitter * .pi / 180
            let x = CGFloat(cos(ang)), y = CGFloat(sin(ang))
            let kz = 1 + (rand() - 0.5) * 2 * Self.sizeVar, b = 1 + (rand() - 0.5) * 2 * Self.brightVar
            return Dot(id: k, start: CGSize(width: x * r0, height: y * r0),
                       end: CGSize(width: x * (r0 + Self.travel), height: y * (r0 + Self.travel)),
                       d: Self.dot * CGFloat(kz), color: color.mixed(with: b >= 1 ? .white : .black, by: abs(b - 1)))
        }
    }

    var body: some View {
        ZStack {
            if let t = frozen {
                ForEach(dots) { p in
                    Circle().fill(p.color).frame(width: p.d, height: p.d)
                        .modifier(SparkleFlight(offset: CGSize(width: p.start.width + (p.end.width - p.start.width) * t,
                                                               height: p.start.height + (p.end.height - p.start.height) * t),
                                                scale: 0.6 + 0.4 * min(1, t * 4) - 0.55 * max(0, t - 0.25) / 0.75, opacity: t < 0.25 ? 1 : 1 - Double((t - 0.25) / 0.75)))
                }
            }
            ForEach(dots) { p in
                if on && !reduceMotion && frozen == nil {
                    // Invisible by construction at rest (scaled to almost nothing at the end of its flight), so if iOS
                    // drops the animation the dot simply never shows; it can't be left sitting on the cell (build 14).
                    // Inserted, iOS's own scale transition grows it back to 0.6 around its own spot and lets it shrink
                    // away. Only built-in transitions: widgets ignore custom ones.
                    // Each dot is drawn at its spot inside a frame the size of the whole burst, so the scale's
                    // anchor (the dot's spot) lies inside the frame: anchors outside a view's frame get clamped.
                    let w = size + 2 * Self.reach
                    let at = UnitPoint(x: 0.5 + p.end.width / w, y: 0.5 + p.end.height / w)
                    Circle().fill(p.color).frame(width: p.d, height: p.d)
                        .position(x: w / 2 + p.end.width, y: w / 2 + p.end.height)
                        .frame(width: w, height: w)
                        .scaleEffect(Self.rest, anchor: at)
                        .scaleEffect(startFrame ? 0.6 / Self.rest : 1, anchor: at)
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.6 / Self.rest, anchor: at).animation(.timingCurve(0.55, 0, 0.85, 0.45, duration: 0.55)),
                            removal: .identity))
                }
            }
        }
        .frame(width: size + 2 * Self.reach, height: size + 2 * Self.reach)
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One sparkle dot's place along its flight. Its resting state (the end) is invisible, so once inserted it flies
/// from the cell's edge outward, shrinking and fading, and stays gone.
struct SparkleFlight: ViewModifier {
    let offset: CGSize
    let scale: CGFloat
    let opacity: Double
    func body(content: Content) -> some View {
        content.scaleEffect(scale).opacity(opacity).offset(offset)
    }
}

extension Color {
    /// color-mix(in srgb, self, other share): sparkle.js lightens or darkens each dot a little.
    func mixed(with other: Color, by share: Double) -> Color {
        var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let t = CGFloat(min(1, max(0, share)))
        return Color(red: Double(r1 + (r2 - r1) * t), green: Double(g1 + (g2 - g1) * t), blue: Double(b1 + (b2 - b1) * t))
    }
}
