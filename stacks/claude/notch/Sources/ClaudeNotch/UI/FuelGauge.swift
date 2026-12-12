import SwiftUI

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

/// One window's dial. `isOpen` drives the ignition sweep: the needle rests at E while the
/// panel is closed and swings up to the reading, staggered by `index`, when it opens.
struct FuelDial: View {
    let left: Double
    let projectedLeft: Double?
    let low: Bool
    let tone: Tone
    let isOpen: Bool
    let index: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Double = 0

    var body: some View {
        GeometryReader { geo in
            let scale = geo.size.width / DialGeometry.viewBox.width
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in drawFace(&ctx, scale: scale) }
                NeedleShape()
                    .fill(Theme.text)
                    .rotationEffect(
                        .degrees(DialGeometry.angle(left: shown)),
                        anchor: UnitPoint(
                            x: DialGeometry.center.x / DialGeometry.viewBox.width,
                            y: DialGeometry.center.y / DialGeometry.viewBox.height
                        )
                    )
                Circle()
                    .fill(Theme.hub)
                    .overlay(Circle().stroke(Theme.track, lineWidth: 2 * scale))
                    .frame(width: 12 * scale, height: 12 * scale)
                    .position(x: DialGeometry.center.x * scale, y: DialGeometry.center.y * scale)
                // The low-fuel telltale, between the pivot and the top of the dial.
                Image(systemName: "fuelpump.fill")
                    .font(.system(size: 13 * scale, weight: .semibold))
                    .foregroundStyle(Theme.bad)
                    .shadow(color: Theme.bad.opacity(0.6), radius: 4)
                    .position(x: 100 * scale, y: 65 * scale)
                    .opacity(low ? 1 : 0)
                    .accessibilityHidden(!low)
            }
        }
        .aspectRatio(DialGeometry.viewBox.width / DialGeometry.viewBox.height, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("\(Int((left * 100).rounded()))% of allowance left")
        .onAppear { if isOpen { ignite() } }
        .onChange(of: isOpen) { _, open in
            if open { ignite() } else { park() }
        }
        .onChange(of: left) { _, value in
            guard isOpen else { return }
            withAnimation(reduceMotion ? nil : Theme.Motion.needle) { shown = value }
        }
    }

    private func ignite() {
        if reduceMotion {
            shown = left
            return
        }
        withAnimation(Theme.Motion.needle.delay(Theme.Motion.needleDelay + Theme.Motion.needleStagger * Double(index))) {
            shown = left
        }
    }

    /// Back to E without animation once the content has faded, so the next open sweeps.
    /// A reopen mid-collapse finds the needle where it was and leaves it there.
    private func park() {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !isOpen else { return }
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { shown = reduceMotion ? left : 0 }
        }
    }

    private func drawFace(_ ctx: inout GraphicsContext, scale s: CGFloat) {
        let r = DialGeometry.radius
        let a = DialGeometry.angle
        let round = StrokeStyle(lineWidth: 6 * s, lineCap: .round)
        ctx.stroke(DialGeometry.arc(from: a(1), to: a(0), r: r, scale: s), with: .color(Theme.track), style: round)
        ctx.stroke(
            DialGeometry.arc(from: a(MeterText.lowFuelPct / 100), to: a(0), r: r, scale: s),
            with: .color(Theme.bad.opacity(0.85)), style: round
        )
        for f in [0, 0.25, 0.5, 0.75, 1.0] {
            ctx.stroke(DialGeometry.tick(left: f, r0: r - 12, r1: r - 4, scale: s), with: .color(Theme.muted), lineWidth: 1.5 * s)
        }
        let font = Font.system(size: 10 * s, weight: .medium, design: .monospaced)
        ctx.draw(Text("E").font(font).foregroundColor(Theme.muted), at: DialGeometry.polar(a(0), r - 22, scale: s))
        ctx.draw(Text("F").font(font).foregroundColor(Theme.muted), at: DialGeometry.polar(a(1), r - 22, scale: s))
        // Where this pace lands by the reset, drawn only when it is below the needle.
        if let p = projectedLeft, p < left {
            ctx.stroke(
                DialGeometry.tick(left: p, r0: r - 16, r1: r - 2, scale: s),
                with: .color(tone.color.opacity(0.75)),
                style: StrokeStyle(lineWidth: 2 * s, dash: [2 * s, 2 * s])
            )
        }
    }
}

/// The collapsed ear's half-moon: track, a tone-coloured fill from E, and the needle.
/// Static on purpose — nothing moves at idle.
struct MiniGauge: View {
    let left: Double
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let s = size.width / DialGeometry.viewBox.width
            let r = DialGeometry.radius
            let a = DialGeometry.angle
            let w = StrokeStyle(lineWidth: 18 * s, lineCap: .round)
            ctx.stroke(DialGeometry.arc(from: a(1), to: a(0), r: r, scale: s), with: .color(Color.white.opacity(0.18)), style: w)
            if left > 0.005 {
                ctx.stroke(DialGeometry.arc(from: a(left), to: a(0), r: r, scale: s), with: .color(color), style: w)
            }
            var needle = Path()
            needle.move(to: CGPoint(x: DialGeometry.center.x * s, y: DialGeometry.center.y * s))
            needle.addLine(to: DialGeometry.polar(a(left), r - 26, scale: s))
            ctx.stroke(needle, with: .color(color), style: StrokeStyle(lineWidth: 14 * s, lineCap: .round))
        }
        .frame(width: Theme.Collapsed.miniGauge, height: Theme.Collapsed.miniGauge * 0.68)
    }
}
