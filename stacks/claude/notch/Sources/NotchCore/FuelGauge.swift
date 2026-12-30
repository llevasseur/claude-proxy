import SwiftUI

// The fuel dials, shared by Claude Notch and the iPhone and Apple Watch apps in `../ios`.

/// The colours of a dial's own parts. Pace colours come from `Tone`.
public struct DialColors: Sendable {
    public var needle: Color
    public var hub: Color
    public var track: Color
    /// Tick marks, E and F.
    public var marks: Color
    /// The low-fuel light and the last stretch before E.
    public var low: Color

    public init(needle: Color, hub: Color, track: Color, marks: Color, low: Color) {
        self.needle = needle
        self.hub = hub
        self.track = track
        self.marks = marks
        self.low = low
    }

    /// White on the notch's black.
    public static let notch = DialColors(
        needle: .white.opacity(0.92), hub: Color(white: 0.11), track: .white.opacity(0.14),
        marks: .white.opacity(0.55), low: Tone.bad.color)
}

/// The dashboard's dial geometry, in its 200×136 viewBox: a 120° half-moon over the top,
/// E on the right at 60° and F on the left at −60° (clockwise from 12 o'clock), the
/// needle pivoting on (100, 104).
enum DialGeometry {
    static let viewBox = CGSize(width: 200, height: 136)
    static let center = CGPoint(x: 100, y: 104)
    static let radius: CGFloat = 78
    static let emptyDeg: Double = 60
    static let sweepDeg: Double = 120

    /// Needle angle for a fraction left: 0 → E, 1 → F.
    static func angle(left: Double) -> Double { emptyDeg - sweepDeg * left }

    static func polar(_ deg: Double, _ r: CGFloat, scale: CGFloat = 1) -> CGPoint {
        let rad = deg * .pi / 180
        return CGPoint(
            x: (center.x + r * CGFloat(sin(rad))) * scale,
            y: (center.y - r * CGFloat(cos(rad))) * scale
        )
    }

    /// Arc as a polyline, clockwise from `from` to `to` degrees.
    static func arc(from: Double, to: Double, r: CGFloat, scale: CGFloat) -> Path {
        var p = Path()
        let steps = max(2, Int(abs(to - from) / 2))
        for i in 0...steps {
            let d = from + (to - from) * Double(i) / Double(steps)
            let pt = polar(d, r, scale: scale)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }

    static func tick(left: Double, r0: CGFloat, r1: CGFloat, scale: CGFloat) -> Path {
        var p = Path()
        p.move(to: polar(angle(left: left), r0, scale: scale))
        p.addLine(to: polar(angle(left: left), r1, scale: scale))
        return p
    }
}

/// The needle, drawn pointing at 12 o'clock in viewBox units; rotation does the rest.
private struct NeedleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / DialGeometry.viewBox.width
        var p = Path()
        p.move(to: CGPoint(x: 97 * s, y: 112 * s))
        p.addLine(to: CGPoint(x: 100 * s, y: 36 * s))
        p.addLine(to: CGPoint(x: 103 * s, y: 112 * s))
        p.closeSubpath()
        return p
    }
}

/// One window's dial, standing still.
public struct DialFace: View {
    let left: Double
    let projectedLeft: Double?
    let low: Bool
    let tone: Color
    let colors: DialColors
    let marksScale: CGFloat
    /// Where the needle points, when that is not yet the reading.
    let needle: Double

    /// `marksScale` enlarges E, F and the low-fuel light, for a dial too small to read them on.
    public init(
        left: Double, projectedLeft: Double?, low: Bool, tone: Color, colors: DialColors = .notch,
        marksScale: CGFloat = 1, needle: Double? = nil
    ) {
        self.left = left
        self.projectedLeft = projectedLeft
        self.low = low
        self.tone = tone
        self.colors = colors
        self.marksScale = marksScale
        self.needle = needle ?? left
    }

    public var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / DialGeometry.viewBox.width
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in drawFace(&ctx, scale: scale) }
                NeedleShape()
                    .fill(colors.needle)
                    .rotationEffect(
                        .degrees(DialGeometry.angle(left: needle)),
                        anchor: UnitPoint(
                            x: DialGeometry.center.x / DialGeometry.viewBox.width,
                            y: DialGeometry.center.y / DialGeometry.viewBox.height
                        )
                    )
                Circle()
                    .fill(colors.hub)
                    .overlay(Circle().stroke(colors.track, lineWidth: 2 * scale))
                    .frame(width: 12 * scale, height: 12 * scale)
                    .position(x: DialGeometry.center.x * scale, y: DialGeometry.center.y * scale)
                // The low-fuel telltale, between the pivot and the top of the dial.
                Image(systemName: "fuelpump.fill")
                    .font(.system(size: 13 * scale * marksScale, weight: .semibold))
                    .foregroundStyle(colors.low)
                    .shadow(color: colors.low.opacity(0.6), radius: 4)
                    .position(x: 100 * scale, y: 65 * scale)
                    .opacity(low ? 1 : 0)
                    .accessibilityHidden(!low)
            }
        }
        .aspectRatio(DialGeometry.viewBox.width / DialGeometry.viewBox.height, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("\(Int((left * 100).rounded()))% of allowance left")
    }

    private func drawFace(_ ctx: inout GraphicsContext, scale s: CGFloat) {
        let r = DialGeometry.radius
        let a = DialGeometry.angle
        let round = StrokeStyle(lineWidth: 6 * s, lineCap: .round)
        ctx.stroke(DialGeometry.arc(from: a(1), to: a(0), r: r, scale: s), with: .color(colors.track), style: round)
        ctx.stroke(
            DialGeometry.arc(from: a(MeterText.lowFuelPct / 100), to: a(0), r: r, scale: s),
            with: .color(colors.low.opacity(0.85)), style: round
        )
        for f in [0, 0.25, 0.5, 0.75, 1.0] {
            ctx.stroke(DialGeometry.tick(left: f, r0: r - 12, r1: r - 4, scale: s), with: .color(colors.marks), lineWidth: 1.5 * s)
        }
        // Larger letters sit further in, clear of the ticks.
        let marksInset = 1 + (marksScale - 1) * 0.3
        let font = Font.system(size: 10 * s * marksScale, weight: .medium, design: .monospaced)
        ctx.draw(Text("E").font(font).foregroundColor(colors.marks), at: DialGeometry.polar(a(0), r - 22 * marksInset, scale: s))
        ctx.draw(Text("F").font(font).foregroundColor(colors.marks), at: DialGeometry.polar(a(1), r - 22 * marksInset, scale: s))
        // Where this pace lands by the reset, drawn only when it is below the needle.
        if let p = projectedLeft, p < left {
            ctx.stroke(
                DialGeometry.tick(left: p, r0: r - 16, r1: r - 2, scale: s),
                with: .color(tone.opacity(0.75)),
                style: StrokeStyle(lineWidth: 2 * s, dash: [2 * s, 2 * s])
            )
        }
    }
}

/// A dial that sweeps. The needle rests at E while `isOpen` is false and swings up to the
/// reading, staggered by `index`, when it opens.
public struct FuelDial: View {
    let left: Double
    let projectedLeft: Double?
    let low: Bool
    let tone: Color
    let colors: DialColors
    let marksScale: CGFloat
    let isOpen: Bool
    let index: Int
    let parkDelay: TimeInterval

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0
    @State private var parking: Task<Void, Never>?

    private static let motion = Animation.spring(response: 0.55, dampingFraction: 0.8)
    private static let delay = 0.08
    private static let stagger = 0.04

    /// `parkDelay` is how long after closing the needle drops back to E: long enough for the
    /// notch's content to fade first.
    public init(
        left: Double, projectedLeft: Double?, low: Bool, tone: Color, colors: DialColors = .notch,
        marksScale: CGFloat = 1, isOpen: Bool, index: Int, parkDelay: TimeInterval = 0.25
    ) {
        self.left = left
        self.projectedLeft = projectedLeft
        self.low = low
        self.tone = tone
        self.colors = colors
        self.marksScale = marksScale
        self.isOpen = isOpen
        self.index = index
        self.parkDelay = parkDelay
    }

    public var body: some View {
        DialFace(
            left: left, projectedLeft: projectedLeft, low: low, tone: tone, colors: colors, marksScale: marksScale,
            needle: shown
        )
        .onAppear { if isOpen { ignite() } }
        .onChange(of: isOpen) { _, open in
            if open { ignite() } else { park() }
        }
        .onChange(of: left) { _, value in
            guard isOpen else { return }
            withAnimation(reduceMotion ? nil : Self.motion) { shown = value }
        }
    }

    private func ignite() {
        parking?.cancel()
        if reduceMotion {
            shown = left
            return
        }
        withAnimation(Self.motion.delay(Self.delay + Self.stagger * Double(index))) {
            shown = left
        }
    }

    /// Back to E without animation once the content has faded, so the next open sweeps.
    /// A reopen mid-collapse finds the needle where it was and leaves it there.
    private func park() {
        parking?.cancel()
        guard parkDelay > 0 else { return dropNeedle() }
        parking = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(parkDelay * 1_000_000_000))
            // `isOpen` here is still the closed value this task started with, so a reopen cancels.
            if !Task.isCancelled { dropNeedle() }
        }
    }

    private func dropNeedle() {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { shown = reduceMotion ? left : 0 }
    }
}

/// The smallest gauge, for the collapsed notch and the round Lock Screen widget: track, a fill
/// from E in one colour, and the needle. Static on purpose — nothing moves at idle.
public struct MiniGauge: View {
    /// Nil draws the track alone: a needle at E would claim the allowance is spent.
    let left: Double?
    let color: Color
    let track: Color

    public init(left: Double?, color: Color, track: Color = .white.opacity(0.18)) {
        self.left = left
        self.color = color
        self.track = track
    }

    public var body: some View {
        Canvas { ctx, size in
            let s = size.width / DialGeometry.viewBox.width
            let r = DialGeometry.radius
            let a = DialGeometry.angle
            let w = StrokeStyle(lineWidth: 18 * s, lineCap: .round)
            ctx.stroke(DialGeometry.arc(from: a(1), to: a(0), r: r, scale: s), with: .color(track), style: w)
            guard let left else { return }
            if left > 0.005 {
                ctx.stroke(DialGeometry.arc(from: a(left), to: a(0), r: r, scale: s), with: .color(color), style: w)
            }
            var needle = Path()
            needle.move(to: CGPoint(x: DialGeometry.center.x * s, y: DialGeometry.center.y * s))
            needle.addLine(to: DialGeometry.polar(a(left), r - 26, scale: s))
            ctx.stroke(needle, with: .color(color), style: StrokeStyle(lineWidth: 14 * s, lineCap: .round))
        }
    }
}
