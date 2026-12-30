import Combine
import Foundation

/// Cadences the store runs on. Tests shrink them; the defaults are the product's.
public struct NotchTiming: Sendable {
    /// Usage poll while the stream is up (a fallback only).
    public var pollInterval: TimeInterval = 60
    /// Usage poll while the stream is down.
    public var downPollInterval: TimeInterval = 15
    /// Retry cadence while nothing has answered, for the first `fastRetryWindow` seconds.
    public var fastRetryInterval: TimeInterval = 2
    public var fastRetryWindow: TimeInterval = 30
    public var streamBackoffMin: TimeInterval = 1
    public var streamBackoffMax: TimeInterval = 30
    /// Cost refresh cadence while the panel is open.
    public var costInterval: TimeInterval = 30
    /// On panel open, usage older than this is refetched.
    public var staleUsageAge: TimeInterval = 20

    public init() {}
}

/// The one object the panel observes. The public surface here is a contract with the UI
/// target — add to it freely, but do not rename or remove what is declared.
@MainActor
public final class NotchStore: ObservableObject {
    /// Last known meters. Kept across an outage so the panel can show them dimmed.
    @Published public private(set) var usage: UsageSnapshot?
    @Published public private(set) var freshness: Freshness = .loading
    /// When `usage` last changed.
    @Published public private(set) var usageUpdatedAt: Date?

    /// The cost section's filter; setting it refetches.
    @Published public var costRange: CostRange = .today {
        didSet { if costRange != oldValue { refreshCost() } }
    }
    /// Summed cost for `costRange`. Nil until the first answer.
    @Published public private(set) var cost: CostSummary?
    @Published public private(set) var costIsLoading = false
    @Published public private(set) var costError: String?

    public let baseURL: URL

    private let api: NotchAPI
    private let stream: UsageStreaming
    private let timing: NotchTiming
    private let clock: @Sendable () -> Date
    private var isPreview = false

    private var started = false
    private var streamTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var costTimer: Task<Void, Never>?
    private var costTask: Task<Void, Never>?
    private var costSeq = 0
    private var usageSeq = 0
    private var usageAppliedSeq = 0

    private var streamConnected = false
    /// Whether the latest `/api/usage` fetch succeeded.
    private var pollHealthy = false
    /// When the current stretch without an answer began (start, or the first failure).
    private var outageStart: Date?
    private var lastAnswerAt: Date?

    public convenience init(provider: UsageProvider = .claude, baseURL: URL = URL(string: "http://127.0.0.1:8788")!) {
        self.init(
            baseURL: baseURL, api: APIClient(baseURL: baseURL, provider: provider), stream: SSEClient(baseURL: baseURL))
    }

    /// Inject the transport; used by tests and available to anything that wants another source.
    public init(
        baseURL: URL, api: NotchAPI, stream: UsageStreaming, timing: NotchTiming = NotchTiming(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.baseURL = baseURL
        self.api = api
        self.stream = stream
        self.timing = timing
        self.clock = now
    }

    // MARK: Lifecycle

    /// Begin streaming usage and polling as a fallback. Idempotent.
    public func start() {
        guard !started, !isPreview else { return }
        started = true
        outageStart = clock()
        Task { [weak self] in await self?.refreshUsage() }
        streamTask = Task { [weak self] in await self?.runStream() }
        pollTask = Task { [weak self] in await self?.runPoll() }
    }

    public func stop() {
        started = false
        streamTask?.cancel()
        pollTask?.cancel()
        costTimer?.cancel()
        costTask?.cancel()
        streamTask = nil
        pollTask = nil
        costTimer = nil
        costTask = nil
        streamConnected = false
        // A request still in flight when the user left must not repaint the panel.
        costSeq += 1
        usageSeq += 1
        costIsLoading = false
    }

    /// The panel is on screen: fetch now, and keep cost fresh while it stays open.
    public func panelDidOpen() {
        guard !isPreview else { return }
        costTimer?.cancel()
        refreshCost()
        if lastAnswerAt.map({ clock().timeIntervalSince($0) > timing.staleUsageAge }) ?? true {
            Task { [weak self] in await self?.refreshUsage() }
        }
        let interval = timing.costInterval
        costTimer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: Self.nanos(interval)) } catch { return }
                guard let self else { return }
                self.refreshCost()
            }
        }
    }

    public func panelDidClose() {
        costTimer?.cancel()
        costTimer = nil
    }

    // MARK: Usage

    private static func nanos(_ s: TimeInterval) -> UInt64 { UInt64(max(s, 0.001) * 1_000_000_000) }

    private func applyUsage(_ snapshot: UsageSnapshot) {
        lastAnswerAt = clock()
        if snapshot != usage {
            usage = snapshot
            usageUpdatedAt = clock()
        }
    }

    private func setFreshnessForCurrentState() {
        if streamConnected {
            freshness = .live
        } else if pollHealthy {
            freshness = .polling
        } else {
            freshness = .offline(since: outageStart ?? clock())
        }
    }

    private func refreshUsage() async {
        usageSeq += 1
        let seq = usageSeq
        do {
            let snapshot = try await api.usage()
            guard !Task.isCancelled, seq > usageAppliedSeq else { return }
            usageAppliedSeq = seq
            applyUsage(snapshot)
            pollHealthy = true
            outageStart = nil
            setFreshnessForCurrentState()
        } catch {
            guard !Task.isCancelled, seq > usageAppliedSeq else { return }
            pollHealthy = false
            if outageStart == nil { outageStart = clock() }
            setFreshnessForCurrentState()
        }
    }

    private func nextPollInterval() -> TimeInterval {
        if !pollHealthy {
            let elapsed = clock().timeIntervalSince(outageStart ?? clock())
            return elapsed < timing.fastRetryWindow ? timing.fastRetryInterval : timing.downPollInterval
        }
        return streamConnected ? timing.pollInterval : timing.downPollInterval
    }

    private func runPoll() async {
        while !Task.isCancelled {
            let interval = nextPollInterval()
            do { try await Task.sleep(nanoseconds: Self.nanos(interval)) } catch { return }
            await refreshUsage()
        }
    }

    private func runStream() async {
        var backoff = timing.streamBackoffMin
        while !Task.isCancelled {
            do {
                for try await event in stream.events() {
                    switch event {
                    case .connected:
                        streamConnected = true
                        pollHealthy = true
                        outageStart = nil
                        backoff = timing.streamBackoffMin
                        setFreshnessForCurrentState()
                    case .usage(let snapshot):
                        applyUsage(snapshot)
                    }
                }
            } catch {
                // Falls through to the reconnect below; the cause does not change what we do.
            }
            if Task.isCancelled { return }
            if streamConnected {
                streamConnected = false
                setFreshnessForCurrentState()
                // Find out right away whether only the stream died or the whole server did.
                Task { [weak self] in await self?.refreshUsage() }
            }
            do { try await Task.sleep(nanoseconds: Self.nanos(backoff)) } catch { return }
            backoff = min(backoff * 2, timing.streamBackoffMax)
        }
    }

    /// The window the collapsed notch speaks for: the one closest to trouble.
    public var headlineMeter: UsageWindowMeter? { UsageMath.headline(usage?.windows ?? []) }

    // MARK: Cost

    public func refreshCost() {
        guard !isPreview else { return }
        let range = costRange
        let now = clock()
        costSeq += 1
        let seq = costSeq
        costTask?.cancel()
        guard let days = CostAggregator.daysToFetch(for: range, now: now) else {
            costTask = nil
            costIsLoading = false
            costError = "Pick a valid date range"
            return
        }
        costIsLoading = true
        costError = nil
        let api = self.api
        costTask = Task { [weak self] in
            let result: Result<[DayDigest], Error>
            do { result = .success(try await api.trends(days: days)) } catch { result = .failure(error) }
            guard let self else { return }
            // A newer request, a changed range, or stop() has superseded this answer.
            guard seq == self.costSeq, range == self.costRange else { return }
            self.costIsLoading = false
            switch result {
            case .success(let digests):
                if let summary = CostAggregator.summarize(range: range, digests: digests, now: now) {
                    self.cost = summary
                    self.costError = nil
                } else {
                    self.costError = "Pick a valid date range"
                }
            case .failure(let error):
                self.costError = APIError.userMessage(for: error)
            }
        }
    }

    // MARK: Preview

    /// Fixture state for layout work and screenshots; touches no network.
    public static func preview(provider: UsageProvider = .claude) -> NotchStore {
        let store = NotchStore(provider: provider)
        store.isPreview = true
        let now = Date()
        store.usage = provider == .gpt ? PreviewFixtures.gptUsage(now: now) : PreviewFixtures.usage(now: now)
        store.usageUpdatedAt = now
        store.freshness = .live
        store.costRange = .last(days: 7)
        store.cost = PreviewFixtures.cost(now: now, provider: provider)
        return store
    }
}

enum PreviewFixtures {
    static func usage(now: Date) -> UsageSnapshot {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func meter(_ kind: String, _ label: String, _ util: Double, _ status: PaceStatus, _ elapsed: Double,
                   _ projected: Double, resetIn: TimeInterval, _ blurb: String) -> UsageWindowMeter {
            UsageWindowMeter(
                kind: kind, label: label, utilization: util, resetsAt: iso.string(from: now.addingTimeInterval(resetIn)),
                source: "live", learned: nil, usedUnits: nil, limitUnits: nil, coverage: 1,
                pace: UsagePace(
                    status: status, elapsed: elapsed, projected: projected,
                    exhaustsInMs: projected > 1 ? resetIn * 1000 * 0.6 : nil, blurb: blurb))
        }
        return UsageSnapshot(
            windows: [
                meter("5h", "5-hour window", 0.12, .safe, 0.4, 0.3, resetIn: 3 * 3600, "Well within limits."),
                meter("week", "Weekly window", 0.58, .onPace, 0.55, 0.95, resetIn: 3 * 86400, "Tracking close to the limit."),
                meter("weekFable", "Weekly Fable", 0.71, .aggressive, 0.4, 1.6, resetIn: 4 * 86400,
                      "Using this allowance faster than it refills."),
            ],
            unavailable: nil, observedAt: iso.string(from: now))
    }

    static func gptUsage(now: Date) -> UsageSnapshot {
        let claude = usage(now: now)
        var windows = claude.windows.filter { $0.kind != "weekFable" }
        windows[0].utilization = 0.41
        windows[1].utilization = 0.12
        windows[1].pace = UsagePace(status: .safe, elapsed: 0.55, projected: 0.22, exhaustsInMs: nil, blurb: "Well within limits.")
        // Two hours old: GPT limits only arrive with a request.
        let iso = ISO8601DateFormatter()
        return UsageSnapshot(windows: windows, unavailable: nil, observedAt: iso.string(from: now.addingTimeInterval(-7200)))
    }

    static func cost(now: Date, provider: UsageProvider) -> CostSummary {
        let today = DayKey.today(now: now)
        let gpt = provider == .gpt
        let totals: [Double] = gpt ? [0, 1.27, 1.21, 14.19, 0, 3.4, 5.8] : [18.4, 42.1, 0, 9.45, 31.7, 55.2, 76.74]
        let reqs = [210, 540, 0, 189, 402, 760, 1043]
        let digests: [DayDigest] = totals.enumerated().compactMap { i, total in
            guard total > 0, let date = DayKey.shift(today, by: i - 6) else { return nil }
            return DayDigest(
                date: date, requestCount: reqs[i],
                tokens: DigestTokens(
                    input: 400, output: total * 1400, cacheRead: total * 1_900_000, cacheCreation: total * 50_000,
                    realInput: total * 1_960_000),
                cost: CostBreakdown(
                    input: total * (gpt ? 0.33 : 0.001), output: total * 0.27, cacheWrite: gpt ? 0 : total * 0.33,
                    cacheRead: total * 0.4,
                    total: total),
                models: [
                    gpt ? "gpt-6.2-sol" : "claude-opus-5-5": Int(Double(reqs[i]) * 0.9),
                    gpt ? "gpt-6-luna" : "claude-fable-5-2": reqs[i] - Int(Double(reqs[i]) * 0.9),
                ])
        }
        return CostAggregator.summarize(range: .last(days: 7), digests: digests, now: now)!
    }
}
