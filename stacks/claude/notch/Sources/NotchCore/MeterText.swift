import Foundation

/// How much of a window is left, and the word for its pace. Shared by Claude Notch and the
/// iPhone app, so a needle and the number beside it always agree.
public enum MeterText {
    public static func status(_ w: UsageWindowMeter) -> String {
        if w.learned != nil {
            switch w.pace.status {
            case .safe: return "Below record"
            case .onPace: return "Near record"
            case .aggressive: return "Passing record"
            case .exhausted: return "New record"
            }
        }
        switch w.pace.status {
        case .safe: return "Within limits"
        case .onPace: return "Near limit"
        case .aggressive: return "Too aggressive"
        case .exhausted: return "Limit reached"
        }
    }

    /// Percent of the allowance left, 0…100.
    public static func remaining(_ w: UsageWindowMeter) -> Double {
        max(0, 100 - w.utilization * 100)
    }

    /// Fraction left for the dial, clamped to the sweep.
    public static func left(_ w: UsageWindowMeter) -> Double {
        min(1, max(0, 1 - w.utilization))
    }

    public static func projectedLeft(_ w: UsageWindowMeter) -> Double? {
        w.pace.projected.map { min(1, max(0, 1 - $0)) }
    }

    /// Below this much allowance left, the low-fuel lamp lights.
    public static let lowFuelPct: Double = 10

    public static func isLow(_ w: UsageWindowMeter) -> Bool { remaining(w) <= lowFuelPct }

    /// "69" or, under ten, "4.2".
    public static func remainingDigits(_ w: UsageWindowMeter) -> String {
        let r = remaining(w)
        return r < 10 ? String(format: "%.1f", r) : String(Int(r.rounded()))
    }
}
