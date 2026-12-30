import Foundation

// The wire shapes below mirror what claude's server already sends — `/api/usage` and
// `/api/trends` — and codex's server answers in the same shapes. Only the fields the notch
// draws are decoded. Unknown keys are ignored, so a server can grow a payload without
// breaking this client.

/// Whose allowance and cost a reading describes. Each has its own server and its own store;
/// nothing is summed across the two.
public enum UsageProvider: String, CaseIterable, Sendable, Identifiable {
    case claude
    case gpt

    public var id: Self { self }

    public var title: String {
        switch self {
        case .claude: "Claude"
        case .gpt: "GPT"
        }
    }

    /// Where the daily digests live. codex's `/api/trends` is a different, older shape.
    var digestsPath: String {
        switch self {
        case .claude: "/api/trends"
        case .gpt: "/api/digests"
        }
    }
}

public enum PaceStatus: String, Codable, Sendable {
    case safe
    case onPace = "on-pace"
    case aggressive
    case exhausted
}

public struct UsagePace: Codable, Sendable, Equatable {
    public var status: PaceStatus
    public var elapsed: Double
    /// Utilization this rate lands on by the window's end; nil when unknowable.
    public var projected: Double?
    public var exhaustsInMs: Double?
    public var blurb: String

    public init(status: PaceStatus, elapsed: Double, projected: Double?, exhaustsInMs: Double?, blurb: String) {
        self.status = status
        self.elapsed = elapsed
        self.projected = projected
        self.exhaustsInMs = exhaustsInMs
        self.blurb = blurb
    }
}

public struct LearnedCeiling: Codable, Sendable, Equatable {
    public var units: Double
    public var windows: Int
    public var observedMs: Double

    public init(units: Double, windows: Int, observedMs: Double) {
        self.units = units
        self.windows = windows
        self.observedMs = observedMs
    }
}

/// One allowance window: `5h`, `week` or `weekFable`.
public struct UsageWindowMeter: Codable, Sendable, Equatable, Identifiable {
    public var kind: String
    public var label: String
    /// Fraction of the allowance consumed. Can exceed 1 on the estimated path.
    public var utilization: Double
    public var resetsAt: String?
    /// `live`, `headers`, `estimated` or `learned`.
    public var source: String
    public var learned: LearnedCeiling?
    public var usedUnits: Double?
    public var limitUnits: Double?
    public var coverage: Double
    public var pace: UsagePace

    public var id: String { kind }

    public init(
        kind: String, label: String, utilization: Double, resetsAt: String?, source: String,
        learned: LearnedCeiling?, usedUnits: Double?, limitUnits: Double?, coverage: Double, pace: UsagePace
    ) {
        self.kind = kind
        self.label = label
        self.utilization = utilization
        self.resetsAt = resetsAt
        self.source = source
        self.learned = learned
        self.usedUnits = usedUnits
        self.limitUnits = limitUnits
        self.coverage = coverage
        self.pace = pace
    }
}

public struct UsageSnapshot: Codable, Sendable, Equatable {
    public var windows: [UsageWindowMeter]
    /// Why there is nothing to show, when `windows` is empty.
    public var unavailable: String?
    /// Something to say beside the windows, such as one that has reset since the reading.
    public var note: String?
    public var observedAt: String?

    public init(windows: [UsageWindowMeter], unavailable: String?, note: String? = nil, observedAt: String?) {
        self.windows = windows
        self.unavailable = unavailable
        self.note = note
        self.observedAt = observedAt
    }
}

public struct UsageResponse: Codable, Sendable, Equatable {
    public var usage: UsageSnapshot
    public init(usage: UsageSnapshot) { self.usage = usage }
}

public struct CostBreakdown: Codable, Sendable, Equatable {
    public var input: Double
    public var output: Double
    public var cacheWrite: Double
    public var cacheRead: Double
    public var total: Double

    public init(input: Double, output: Double, cacheWrite: Double, cacheRead: Double, total: Double) {
        self.input = input
        self.output = output
        self.cacheWrite = cacheWrite
        self.cacheRead = cacheRead
        self.total = total
    }

    public static let zero = CostBreakdown(input: 0, output: 0, cacheWrite: 0, cacheRead: 0, total: 0)
}

public struct DigestTokens: Codable, Sendable, Equatable {
    public var input: Double
    public var output: Double
    public var cacheRead: Double
    public var cacheCreation: Double
    public var realInput: Double

    public init(input: Double, output: Double, cacheRead: Double, cacheCreation: Double, realInput: Double) {
        self.input = input
        self.output = output
        self.cacheRead = cacheRead
        self.cacheCreation = cacheCreation
        self.realInput = realInput
    }
}

/// One day of `/api/trends`. `date` is `YYYY-MM-DD` in the server's report timezone.
public struct DayDigest: Codable, Sendable, Equatable, Identifiable {
    public var date: String
    public var requestCount: Int
    public var tokens: DigestTokens
    public var cost: CostBreakdown
    public var models: [String: Int]
    /// Requests with no known price, so missing from `cost`. Only codex's server sends it.
    public var unpricedRequests: Int?

    public var id: String { date }

    public init(
        date: String, requestCount: Int, tokens: DigestTokens, cost: CostBreakdown, models: [String: Int],
        unpricedRequests: Int? = nil
    ) {
        self.unpricedRequests = unpricedRequests
        self.date = date
        self.requestCount = requestCount
        self.tokens = tokens
        self.cost = cost
        self.models = models
    }
}

public struct TrendsResponse: Codable, Sendable, Equatable {
    public var digests: [DayDigest]
    public init(digests: [DayDigest]) { self.digests = digests }
}

// MARK: - What the panel draws

/// The cost section's date filter. `custom` bounds are inclusive `YYYY-MM-DD` day keys.
public enum CostRange: Hashable, Sendable {
    case today
    case last(days: Int)
    case custom(from: String, to: String)
}

public struct DayCost: Sendable, Equatable, Identifiable {
    public var date: String
    public var total: Double
    public var requests: Int
    public var id: String { date }

    public init(date: String, total: Double, requests: Int) {
        self.date = date
        self.total = total
        self.requests = requests
    }
}

/// Everything the cost section shows for one range, already summed.
public struct CostSummary: Sendable, Equatable {
    public var range: CostRange
    public var cost: CostBreakdown
    public var requests: Int
    public var realInputTokens: Double
    public var outputTokens: Double
    /// Cache reads as a share of real input, 0…1.
    public var cacheHitRatio: Double
    /// One entry per day in the range, oldest first, idle days included as zeros.
    public var days: [DayCost]
    /// Request counts by model id, busiest first.
    public var models: [(id: String, requests: Int)]
    /// Requests the total leaves out because their model has no known price.
    public var unpricedRequests: Int

    public init(
        range: CostRange, cost: CostBreakdown, requests: Int, realInputTokens: Double, outputTokens: Double,
        cacheHitRatio: Double, days: [DayCost], models: [(id: String, requests: Int)], unpricedRequests: Int = 0
    ) {
        self.unpricedRequests = unpricedRequests
        self.range = range
        self.cost = cost
        self.requests = requests
        self.realInputTokens = realInputTokens
        self.outputTokens = outputTokens
        self.cacheHitRatio = cacheHitRatio
        self.days = days
        self.models = models
    }

    public static func == (a: CostSummary, b: CostSummary) -> Bool {
        a.range == b.range && a.cost == b.cost && a.requests == b.requests
            && a.realInputTokens == b.realInputTokens && a.outputTokens == b.outputTokens
            && a.cacheHitRatio == b.cacheHitRatio && a.days == b.days && a.unpricedRequests == b.unpricedRequests
            && a.models.map(\.id) == b.models.map(\.id) && a.models.map(\.requests) == b.models.map(\.requests)
    }
}

/// Whether the numbers on screen are current.
public enum Freshness: Sendable, Equatable {
    /// Nothing has answered yet.
    case loading
    /// The usage stream is connected.
    case live
    /// The stream is down but polling answers.
    case polling
    /// The server is unreachable; anything shown is the last known reading.
    case offline(since: Date)
}
