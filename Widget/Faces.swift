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
