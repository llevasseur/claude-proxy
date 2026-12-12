import Foundation

/// `YYYY-MM-DD` day-key arithmetic. The server buckets days in Eastern time
/// (`REPORT_TZ` in claude-core), so "today" is computed there too — never in the
/// Mac's own zone, which would disagree with the server for part of every day.
/// Everything is pure: `now` comes in as a parameter.
public enum DayKey {
    public static let reportTimeZone = TimeZone(identifier: "America/New_York")!

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    private static let eastern: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = reportTimeZone
        return c
    }()

    private static func format(_ y: Int, _ m: Int, _ d: Int) -> String {
        String(format: "%04d-%02d-%02d", y, m, d)
    }

    /// Today's key in the report timezone.
    public static func today(now: Date) -> String {
        let c = eastern.dateComponents([.year, .month, .day], from: now)
        return format(c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// True only for a real calendar day written as `YYYY-MM-DD` (rejects `2026-02-30`).
    public static func isValid(_ key: String) -> Bool {
        date(key) != nil
    }

    private static func date(_ key: String) -> Date? {
        let b = Array(key.utf8)
        guard b.count == 10, b[4] == 0x2D, b[7] == 0x2D else { return nil }
        for i in [0, 1, 2, 3, 5, 6, 8, 9] where !(0x30...0x39).contains(b[i]) { return nil }
        guard let y = Int(key.prefix(4)), let m = Int(key.dropFirst(5).prefix(2)), let d = Int(key.suffix(2)) else {
            return nil
        }
        guard let date = utc.date(from: DateComponents(year: y, month: m, day: d, hour: 12)) else { return nil }
        let back = utc.dateComponents([.year, .month, .day], from: date)
        guard back.year == y, back.month == m, back.day == d else { return nil }
        return date
    }

    /// The key `n` days from `key` (negative goes back); nil when `key` is not valid.
    public static func shift(_ key: String, by n: Int) -> String? {
        guard let d = date(key), let moved = utc.date(byAdding: .day, value: n, to: d) else { return nil }
        let c = utc.dateComponents([.year, .month, .day], from: moved)
        return format(c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    /// Whole days from `from` to `to` (`to` later is positive); nil if either is invalid.
    public static func distance(from: String, to: String) -> Int? {
        guard let a = date(from), let b = date(to) else { return nil }
        return utc.dateComponents([.day], from: a, to: b).day
    }

    /// Every key from `from` through `to` inclusive, oldest first. Empty when either end is
    /// invalid or `from` is after `to`. `limit` caps the count, keeping the newest days.
    public static func enumerate(from: String, through to: String, limit: Int = 400) -> [String] {
        guard let span = distance(from: from, to: to), span >= 0 else { return [] }
        let count = min(span + 1, max(limit, 1))
        let start = span + 1 - count
        return (start...span).compactMap { shift(from, by: $0) }
    }

    /// Short label such as `Dec 12` for a key; the key itself when invalid.
    public static func shortLabel(_ key: String) -> String {
        guard isValid(key), let m = Int(key.dropFirst(5).prefix(2)), let d = Int(key.suffix(2)) else { return key }
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        return "\(months[m - 1]) \(d)"
    }
}
