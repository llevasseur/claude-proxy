import Foundation
import NotchCore

/// Plain values shaped like `Fixtures/usage.json` and `trends-7d.json`, for `--preview`
/// while the store's own fixture is not wired, and for laying out views from values.
/// Times are relative to `now` so the foot text reads the way it would live.
enum PreviewFixtures {
    static func usage(now: Date = Date()) -> UsageSnapshot {
        let iso = ISO8601DateFormatter()
        func at(_ seconds: TimeInterval) -> String { iso.string(from: now.addingTimeInterval(seconds)) }
        return UsageSnapshot(
            windows: [
                UsageWindowMeter(
                    kind: "5h", label: "5-hour window", utilization: 0.33, resetsAt: at(3 * 3600 + 180),
                    source: "live", learned: nil, usedUnits: nil, limitUnits: nil, coverage: 1,
                    pace: UsagePace(
                        status: .onPace, elapsed: 0.389, projected: 0.848, exhaustsInMs: 14_215_921,
                        blurb: "Tracking close to the 5-hour window limit — 33% used, projecting about 85% by the time it resets in 3h 3m. Within limits, but not much slack."
                    )
                ),
                UsageWindowMeter(
                    kind: "week", label: "Weekly window", utilization: 0.05, resetsAt: at(6 * 86400 + 18 * 3600),
                    source: "live", learned: nil, usedUnits: nil, limitUnits: nil, coverage: 1,
                    pace: UsagePace(
                        status: .aggressive, elapsed: 0.036, projected: 1.374, exhaustsInMs: 418_035_568,
                        blurb: "Using the Weekly window allowance faster than it refills — 5% spent with 96% of the window left, so you'd hit the cap in about 4d 20h — 1d 21h short of the reset. Ease off to stay under it."
                    )
                ),
                UsageWindowMeter(
                    kind: "weekFable", label: "Weekly Fable", utilization: 0.93, resetsAt: at(6 * 86400 + 18 * 3600),
                    source: "live", learned: nil, usedUnits: nil, limitUnits: nil, coverage: 1,
                    pace: UsagePace(
                        status: .exhausted, elapsed: 0.036, projected: 1.6, exhaustsInMs: 30_000_000,
                        blurb: "The Weekly Fable allowance is nearly spent — 93% used with most of the week to go. Expect to hit the cap within the day."
                    )
                ),
            ],
            unavailable: nil,
            observedAt: iso.string(from: now)
        )
    }

    /// Daily totals for the last `count` days, oldest first; the last two match trends-7d.json.
    static func days(count: Int, now: Date = Date()) -> [DayCost] {
        let today = DayKey.today(now: now)
        let pattern: [(Double, Int)] = [(31.2, 402), (0, 0), (18.6, 251), (44.9, 588), (12.3, 140), (9.45, 189), (76.88, 1043)]
        return (0..<count).map { i in
            let back = count - 1 - i
            let key = DayKey.shift(today, by: -back) ?? today
            let p = pattern[(pattern.count - 1 - back % pattern.count)]
            return DayCost(date: key, total: p.0, requests: p.1)
        }
    }

    static func cost(for range: CostRange, now: Date = Date()) -> CostSummary {
        let days: [DayCost]
        switch range {
        case .today: days = Self.days(count: 1, now: now)
        case let .last(n): days = Self.days(count: max(1, n), now: now)
        case let .custom(from, to): days = Self.days(count: max(1, (DayKey.distance(from: from, to: to) ?? 0) + 1), now: now)
        }
        let total = days.reduce(0) { $0 + $1.total }
        let requests = days.reduce(0) { $0 + $1.requests }
        // Today's split from trends-7d.json, scaled to the range.
        let k = total / 76.88
        return CostSummary(
            range: range,
            cost: CostBreakdown(input: 0.08 * k, output: 21.27 * k, cacheWrite: 25.2 * k, cacheRead: 30.33 * k, total: total),
            requests: requests,
            realInputTokens: 152_470_317 * k,
            outputTokens: 852_789 * k,
            cacheHitRatio: 0.972,
            days: days,
            models: [("claude-opus-5-5", Int(Double(requests) * 0.92)), ("claude-fable-5-2", Int(Double(requests) * 0.08))]
        )
    }
}
