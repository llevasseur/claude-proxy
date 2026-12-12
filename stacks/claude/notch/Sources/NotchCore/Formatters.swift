import Foundation

/// Compact number formatting for the panel. Locale-independent on purpose: the server's
/// numbers read the same wherever the Mac is set.
public enum Format {
    private static func scaled(_ v: Double, _ suffixes: [String]) -> String {
        var x = abs(v)
        var i = 0
        while x >= 999.5 && i < suffixes.count - 1 {
            x /= 1000
            i += 1
        }
        if i == 0 { return String(format: "%.0f", x) }
        // One decimal below 10 (`1.2K`), none above (`852K`); a `.0` is dropped.
        var s = x < 9.95 ? String(format: "%.1f", x) : String(format: "%.0f", x)
        if s.hasSuffix(".0") { s.removeLast(2) }
        return s + suffixes[i]
    }

    /// `$76.74` under a thousand, `$1.2K` / `$12K` / `$1.2M` above. Cents below a dollar.
    public static func usd(_ value: Double) -> String {
        let sign = value < 0 ? "-" : ""
        let a = abs(value)
        if a >= 1000 { return sign + "$" + scaled(a, ["", "K", "M", "B"]) }
        return sign + "$" + String(format: "%.2f", a)
    }

    /// `152M`, `852K`, `19.8K`-style token counts; plain integers under a thousand.
    public static func tokens(_ value: Double) -> String {
        (value < 0 ? "-" : "") + scaled(value, ["", "K", "M", "B", "T"])
    }

    /// `1,043`-free request counts: same compact scale as tokens.
    public static func count(_ value: Int) -> String { tokens(Double(value)) }

    /// A 0…1 fraction as a whole percent: `97%`.
    public static func percent(_ fraction: Double) -> String {
        guard fraction.isFinite else { return "0%" }
        return String(format: "%.0f%%", fraction * 100)
    }

    /// `3h 3m`, `4d 20h`, `12m`, `<1m`. Two units at most.
    public static func duration(ms: Double) -> String {
        guard ms.isFinite, ms > 0 else { return "0m" }
        let totalMin = Int(ms / 60_000)
        if totalMin < 1 { return "<1m" }
        let d = totalMin / 1440
        let h = (totalMin % 1440) / 60
        let m = totalMin % 60
        if d > 0 { return h > 0 ? "\(d)d \(h)h" : "\(d)d" }
        if h > 0 { return m > 0 ? "\(h)h \(m)m" : "\(h)h" }
        return "\(m)m"
    }
}
