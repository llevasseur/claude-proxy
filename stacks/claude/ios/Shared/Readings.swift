import Foundation
import NotchCore

/// One answer from the server and when it was read.
struct Saved<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
    var value: Value
    var at: Date
}

/// What a widget draws: usage and cost, each either just read or saved earlier.
struct Readings: Equatable, Sendable {
    var usage: Saved<UsageSnapshot>?
    var trends: Saved<[DayDigest]>?
    /// Set when the request failed, so the value beside it (if any) is a saved one.
    var usageFailed = false
    var trendsFailed = false

    static let empty = Readings()

    var isEmpty: Bool { usage == nil && trends == nil }

    /// When the usage on screen was read, if it is a saved reading. The circular widget shows
    /// only usage, so it uses this one.
    var usageStaleSince: Date? { usageFailed ? usage?.at : nil }

    /// The oldest saved reading on screen, or nil when everything is fresh.
    var staleSince: Date? {
        [usageStaleSince, trendsFailed ? trends?.at : nil].compactMap { $0 }.min()
    }

    /// The same values marked as saved, for showing them again before the server has answered.
    var asSaved: Readings {
        var copy = self
        copy.usageFailed = true
        copy.trendsFailed = true
        return copy
    }

    /// Fresh answers win; a request that failed (nil) falls back to what was saved.
    static func resolve(usage: UsageSnapshot?, trends: [DayDigest]?, saved: Readings, now: Date) -> Readings {
        Readings(
            usage: usage.map { Saved(value: $0, at: now) } ?? saved.usage,
            trends: trends.map { Saved(value: $0, at: now) } ?? saved.trends,
            usageFailed: usage == nil,
            trendsFailed: trends == nil)
    }

    var windows: [UsageWindowMeter] { usage?.value.windows ?? [] }

    /// Summed as of when the digests were read, so a reading saved yesterday still shows
    /// yesterday's "today" and not a zero.
    func cost(_ range: CostRange) -> CostSummary? {
        guard let trends else { return nil }
        return CostAggregator.summarize(range: range, digests: trends.value, now: trends.at)
    }
}
