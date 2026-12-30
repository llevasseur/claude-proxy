import Foundation
import NotchCore

/// Wording and arithmetic ported from the dashboard's `UsageMeter.tsx`, so the notch and
/// the web gauge say the same thing about the same window.
enum MeterText {
    static func status(_ w: UsageWindowMeter) -> String {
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
    static func remaining(_ w: UsageWindowMeter) -> Double {
        max(0, 100 - w.utilization * 100)
    }

    /// Fraction left for the dial, clamped to the sweep.
    static func left(_ w: UsageWindowMeter) -> Double {
        min(1, max(0, 1 - w.utilization))
    }

    static func projectedLeft(_ w: UsageWindowMeter) -> Double? {
        w.pace.projected.map { min(1, max(0, 1 - $0)) }
    }

    /// Below this much allowance left, the low-fuel lamp lights.
    static let lowFuelPct: Double = 10

    static func isLow(_ w: UsageWindowMeter) -> Bool { remaining(w) <= lowFuelPct }

    /// "69" or, under ten, "4.2".
    static func remainingDigits(_ w: UsageWindowMeter) -> String {
        let r = remaining(w)
        return r < 10 ? String(format: "%.1f", r) : String(Int(r.rounded()))
    }

    static func parseISO(_ iso: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso)
    }

    /// Local 24-hour clock time, weekday-prefixed once the instant is more than 12h away.
    static func resetClock(_ date: Date, now: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = date.timeIntervalSince(now) <= 12 * 3600 ? "HH:mm" : "EEE HH:mm"
        return f.string(from: date)
    }

    static func resetClock(iso: String, now: Date = Date()) -> String {
        parseISO(iso).map { resetClock($0, now: now) } ?? iso
    }

    /// When the tank runs dry if the pace behind `projected` holds — only when that is
    /// before the reset. Interpolates linearly between now and the reset.
    static func expectedEmpty(_ w: UsageWindowMeter, now: Date = Date()) -> Date? {
        guard let resetsAt = w.resetsAt, let projected = w.pace.projected else { return nil }
        guard projected > 1, projected > w.utilization else { return nil }
        guard let reset = parseISO(resetsAt), reset > now else { return nil }
        let share = (1 - w.utilization) / (projected - w.utilization)
        return now.addingTimeInterval(share * reset.timeIntervalSince(now))
    }

    /// The foot's left half: when it resets, or why the count is soft.
    struct Foot {
        var text: String
        var help: String?
        var isCaveat: Bool
    }

    static func foot(_ w: UsageWindowMeter, now: Date = Date()) -> Foot {
        if let resetsAt = w.resetsAt {
            return Foot(text: "resets \(resetClock(iso: resetsAt, now: now))", help: nil, isCaveat: false)
        }
        if w.source == "reset" {
            return Foot(text: "unused since reset", help: w.pace.blurb, isCaveat: false)
        }
        if w.coverage < 0.95 {
            return Foot(
                text: "partial · \(Int((w.coverage * 100).rounded()))% of window",
                help: "Older logs have rotated out — this is a floor, not a total",
                isCaveat: true
            )
        }
        if let learned = w.learned {
            return Foot(
                text: "inferred · \(learned.windows) windows seen",
                help: "No allowance was reported or configured, so this is measured against the busiest of \(learned.windows) completed windows on record. The real ceiling can only be higher, so the percentage overstates how close you are.",
                isCaveat: true
            )
        }
        return Foot(text: "trailing window", help: nil, isCaveat: false)
    }

    /// The source line, shown only when the number is not Anthropic's own.
    static func source(_ w: UsageWindowMeter) -> String? {
        if ["live", "headers", "reset"].contains(w.source) { return nil }
        if let used = w.usedUnits, let limit = w.limitUnits {
            return "~\(Numbers.integer(used)) / \(Numbers.integer(limit)) units"
        }
        return w.source == "learned" ? "inferred" : "estimated"
    }

    /// The window the collapsed notch speaks for when the store has no opinion:
    /// the worst pace, then the least left.
    static func headline(_ windows: [UsageWindowMeter]) -> UsageWindowMeter? {
        func rank(_ s: PaceStatus) -> Int {
            switch s {
            case .safe: 0
            case .onPace: 1
            case .aggressive: 2
            case .exhausted: 3
            }
        }
        return windows.max { a, b in
            rank(a.pace.status) != rank(b.pace.status)
                ? rank(a.pace.status) < rank(b.pace.status)
                : a.utilization < b.utilization
        }
    }
}

enum Numbers {
    static func integer(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "en_US")
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v.rounded())) ?? String(Int(v))
    }

    static func usd(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: "en_US")
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: v)) ?? String(format: "$%.2f", v)
    }

    /// 852 → "852", 852_789 → "853K", 152_470_317 → "152M", 1_234_567 → "1.2M".
    static func compact(_ v: Double) -> String {
        let units: [(Double, String)] = [(1e9, "B"), (1e6, "M"), (1e3, "K")]
        for (scale, suffix) in units where abs(v) >= scale {
            let x = v / scale
            return x >= 10 ? "\(Int(x.rounded()))\(suffix)" : String(format: "%.1f%@", x, suffix)
        }
        return String(Int(v.rounded()))
    }

    static func ago(_ date: Date, now: Date = Date()) -> String {
        let s = max(0, now.timeIntervalSince(date))
        if s < 45 { return "just now" }
        if s < 3600 { return "\(Int((s / 60).rounded()))m ago" }
        if s < 86400 { return "\(Int(s / 3600))h ago" }
        return "\(Int(s / 86400))d ago"
    }
}
