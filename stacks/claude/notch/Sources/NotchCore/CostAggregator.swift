import Foundation

/// Turns `/api/trends` digests into the `CostSummary` the panel draws. Pure.
public enum CostAggregator {
    public static let maxDays = 365

    /// The inclusive day-key window a range means, with `to` never past today. Nil when the
    /// range is unusable (bad keys, `from` after `to`, or starting after today).
    public static func window(for range: CostRange, now: Date) -> (from: String, to: String)? {
        let today = DayKey.today(now: now)
        switch range {
        case .today:
            return (today, today)
        case .last(let days):
            let n = min(max(days, 1), maxDays)
            guard let from = DayKey.shift(today, by: -(n - 1)) else { return nil }
            return (from, today)
        case .custom(let from, let to):
            guard DayKey.isValid(from), DayKey.isValid(to), from <= to, from <= today else { return nil }
            return (from, min(to, today))
        }
    }

    /// How many trailing days to ask `/api/trends` for so the window is covered, 1…365.
    public static func daysToFetch(for range: CostRange, now: Date) -> Int? {
        guard let w = window(for: range, now: now) else { return nil }
        let today = DayKey.today(now: now)
        guard let back = DayKey.distance(from: w.from, to: today) else { return nil }
        return min(max(back + 1, 1), maxDays)
    }

    /// Sum `digests` over the range's window. Digests outside the window are dropped, a day
    /// absent from the response (the server omits idle days) is a zero, and duplicate keys
    /// are summed. Returns nil when the range is unusable.
    public static func summarize(range: CostRange, digests: [DayDigest], now: Date) -> CostSummary? {
        guard let w = window(for: range, now: now) else { return nil }
        let keys = DayKey.enumerate(from: w.from, through: w.to, limit: maxDays + 1)
        let wanted = Set(keys)
        let inRange = digests.filter { wanted.contains($0.date) }

        var cost = CostBreakdown.zero
        var requests = 0
        var unpriced = 0
        var realInput = 0.0
        var output = 0.0
        var cacheRead = 0.0
        var models: [String: Int] = [:]
        var perDay: [String: (total: Double, requests: Int)] = [:]

        for d in inRange {
            cost.input += d.cost.input
            cost.output += d.cost.output
            cost.cacheWrite += d.cost.cacheWrite
            cost.cacheRead += d.cost.cacheRead
            cost.total += d.cost.total
            requests += d.requestCount
            unpriced += d.unpricedRequests ?? 0
            realInput += d.tokens.realInput
            output += d.tokens.output
            cacheRead += d.tokens.cacheRead
            for (id, n) in d.models { models[id, default: 0] += n }
            let prev = perDay[d.date] ?? (0, 0)
            perDay[d.date] = (prev.total + d.cost.total, prev.requests + d.requestCount)
        }

        let days = keys.map { DayCost(date: $0, total: perDay[$0]?.total ?? 0, requests: perDay[$0]?.requests ?? 0) }
        let sortedModels = models
            .map { (id: $0.key, requests: $0.value) }
            .sorted { $0.requests != $1.requests ? $0.requests > $1.requests : $0.id < $1.id }

        return CostSummary(
            range: range, cost: cost, requests: requests, realInputTokens: realInput, outputTokens: output,
            cacheHitRatio: realInput > 0 ? cacheRead / realInput : 0, days: days, models: sortedModels,
            unpricedRequests: unpriced)
    }
}
