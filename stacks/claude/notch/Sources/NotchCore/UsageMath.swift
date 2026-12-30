import Foundation

public enum UsageMath {
    /// Parse the ISO-8601 stamps the server writes (`...350Z`, fractional seconds optional).
    public static func parseDate(_ iso: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: iso) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: iso)
    }

    /// When the tank runs dry if the current pace holds, and only when that is before the
    /// reset. Port of `expectedEmpty` in admin's `UsageMeter.tsx`: `projected` is where the
    /// burn lands at the reset, so a value over 1 crosses empty on the way, and linear
    /// interpolation between now and the reset names the crossing.
    public static func expectedEmpty(_ w: UsageWindowMeter, now: Date) -> Date? {
        guard let resetsAt = w.resetsAt, let projected = w.pace.projected else { return nil }
        if projected <= 1 || projected <= w.utilization { return nil }
        guard let reset = parseDate(resetsAt), reset > now else { return nil }
        let share = (1 - w.utilization) / (projected - w.utilization)
        let span = reset.timeIntervalSince(now)
        return now.addingTimeInterval(share * span)
    }

    /// Higher is worse.
    public static func severity(_ status: PaceStatus) -> Int {
        switch status {
        case .safe: return 0
        case .onPace: return 1
        case .aggressive: return 2
        case .exhausted: return 3
        }
    }

    /// Worst pace status first, then least allowance left.
    public static func isWorse(_ a: UsageWindowMeter, than b: UsageWindowMeter) -> Bool {
        let (sa, sb) = (severity(a.pace.status), severity(b.pace.status))
        return sa > sb || (sa == sb && a.utilization > b.utilization)
    }

    /// The window closest to trouble: worst pace status first, then least allowance left.
    /// Ties keep the earlier window.
    public static func headline(_ windows: [UsageWindowMeter]) -> UsageWindowMeter? {
        var best: UsageWindowMeter?
        for w in windows {
            guard let b = best else { best = w; continue }
            if isWorse(w, than: b) { best = w }
        }
        return best
    }
}
