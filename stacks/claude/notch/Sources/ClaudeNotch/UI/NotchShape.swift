import SwiftUI

/// The black shape: flush with the top of the screen, flaring out through concave
/// shoulders where it leaves the screen edge, with soft continuous bottom corners.
/// `rect` includes the shoulders, so the body is `rect.width − 2 × shoulder` wide.
struct NotchShape: Shape {
    var shoulder: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(shoulder, bottomRadius) }
        set {
            shoulder = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let s = max(0, min(shoulder, w / 4, h / 2))
        let bodyW = w - 2 * s
        // The corner reaches a little further than its radius and eases in, so the
        // curvature has no kink where it meets the straight edges.
        let r = max(0, min(bottomRadius, bodyW / 2 / 1.28, (h - s) / 1.28))
        let e = r * 1.28
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addQuadCurve(to: CGPoint(x: rect.minX + s, y: rect.minY + s), control: CGPoint(x: rect.minX + s, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.minX + s, y: rect.maxY - e))
        p.addCurve(
            to: CGPoint(x: rect.minX + s + e, y: rect.maxY),
            control1: CGPoint(x: rect.minX + s, y: rect.maxY - e * 0.36),
            control2: CGPoint(x: rect.minX + s + e * 0.36, y: rect.maxY)
        )
        p.addLine(to: CGPoint(x: rect.maxX - s - e, y: rect.maxY))
        p.addCurve(
            to: CGPoint(x: rect.maxX - s, y: rect.maxY - e),
            control1: CGPoint(x: rect.maxX - s - e * 0.36, y: rect.maxY),
            control2: CGPoint(x: rect.maxX - s, y: rect.maxY - e * 0.36)
        )
        p.addLine(to: CGPoint(x: rect.maxX - s, y: rect.minY + s))
        p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: rect.maxX - s, y: rect.minY))
        p.closeSubpath()
        return p
    }
}
