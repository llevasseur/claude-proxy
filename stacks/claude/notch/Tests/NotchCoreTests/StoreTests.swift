import Foundation
import Testing

@testable import NotchCore

/// An API whose answers the test releases by hand, so responses can arrive out of order.
final class ScriptedAPI: NotchAPI, @unchecked Sendable {
    private let lock = NSLock()
    private var trendWaiters: [(days: Int, cont: CheckedContinuation<[DayDigest], Error>)] = []
    private var usageResult: Result<UsageSnapshot, Error> = .failure(URLError(.cannotConnectToHost))

    func setUsage(_ r: Result<UsageSnapshot, Error>) { lock.withLock { usageResult = r } }
    func pendingTrends() -> [Int] { lock.withLock { trendWaiters.map(\.days) } }

    func usage() async throws -> UsageSnapshot { try lock.withLock { usageResult }.get() }

    func trends(days: Int) async throws -> [DayDigest] {
        try await withCheckedThrowingContinuation { c in lock.withLock { trendWaiters.append((days, c)) } }
    }

    /// Answer the oldest pending request for `days`.
    func resolve(days: Int, with digests: [DayDigest]) {
        let w: CheckedContinuation<[DayDigest], Error>? = lock.withLock {
            guard let i = trendWaiters.firstIndex(where: { $0.days == days }) else { return nil }
            return trendWaiters.remove(at: i).cont
        }
        w?.resume(returning: digests)
    }
}

final class ScriptedStream: UsageStreaming, @unchecked Sendable {
    private let lock = NSLock()
    private var conts: [AsyncThrowingStream<UsageStreamEvent, Error>.Continuation] = []
    private var attempts = 0
    var attemptCount: Int { lock.withLock { attempts } }

    func events() -> AsyncThrowingStream<UsageStreamEvent, Error> {
        AsyncThrowingStream { c in lock.withLock { attempts += 1; conts.append(c) } }
    }
    func emit(_ e: UsageStreamEvent) { lock.withLock { conts.last }?.yield(e) }
    func drop() { lock.withLock { conts.last }?.finish(throwing: URLError(.networkConnectionLost)) }
}

func snapshot(_ util: Double) -> UsageSnapshot {
    UsageSnapshot(windows: [meter("5h", util: util, status: .safe)], unavailable: nil, observedAt: nil)
}

func waitUntil(_ timeout: TimeInterval = 3, _ cond: @MainActor () -> Bool) async -> Bool {
    let end = Date().addingTimeInterval(timeout)
    while Date() < end {
        if await cond() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return await cond()
}

@MainActor @Suite struct StoreTests {
    let url = URL(string: "http://127.0.0.1:1")!

    func fast() -> NotchTiming {
        var t = NotchTiming()
        t.pollInterval = 0.2
        t.downPollInterval = 0.1
        t.fastRetryInterval = 0.05
        t.fastRetryWindow = 0.3
        t.streamBackoffMin = 0.05
        t.streamBackoffMax = 0.2
        return t
    }

    @Test func staleCostResponseDoesNotOverwriteCurrentRange() async {
        let api = ScriptedAPI()
        let store = NotchStore(baseURL: url, api: api, stream: ScriptedStream())
        store.costRange = .last(days: 30)
        #expect(await waitUntil { api.pendingTrends() == [30] })
        store.costRange = .last(days: 7)
        #expect(await waitUntil { api.pendingTrends().sorted() == [7, 30] })
        let today = DayKey.today(now: Date())

        api.resolve(days: 7, with: [digest(today, total: 7, requests: 7)])
        #expect(await waitUntil { store.cost?.cost.total == 7 })
        #expect(store.costIsLoading == false)

        // The slow answer for the range the user already left arrives last.
        api.resolve(days: 30, with: [digest(today, total: 30, requests: 30)])
        try? await Task.sleep(nanoseconds: 100_000_000)
        #expect(store.cost?.cost.total == 7)
        #expect(store.cost?.range == .last(days: 7))
        #expect(store.costError == nil)
    }

    @Test func costKeepsPreviousWhileLoadingAndReportsInvalidRange() async {
        let api = ScriptedAPI()
        let store = NotchStore(baseURL: url, api: api, stream: ScriptedStream())
        store.refreshCost()
        #expect(await waitUntil { api.pendingTrends() == [1] })
        #expect(store.costIsLoading)
        api.resolve(days: 1, with: [])
        #expect(await waitUntil { store.cost != nil && !store.costIsLoading })
        store.costRange = .custom(from: "2026-12-10", to: "2026-12-01")
        #expect(store.costError != nil)
        #expect(store.cost != nil)
    }

    @Test func goesLiveThenPollingThenOfflineThenRecovers() async {
        let api = ScriptedAPI()
        let stream = ScriptedStream()
        let store = NotchStore(baseURL: url, api: api, stream: stream, timing: fast())
        #expect(store.freshness == .loading)
        store.start()
        store.start()  // idempotent

        // Server down at launch: offline, and it keeps retrying.
        #expect(await waitUntil { if case .offline = store.freshness { return true } else { return false } })

        // Server arrives: the poll recovers it (polling), then the stream connects (live).
        api.setUsage(.success(snapshot(0.1)))
        #expect(await waitUntil { store.usage?.windows.first?.utilization == 0.1 })
        stream.emit(.connected)
        #expect(await waitUntil { store.freshness == .live })
        stream.emit(.usage(snapshot(0.2)))
        #expect(await waitUntil { store.usage?.windows.first?.utilization == 0.2 })
        #expect(store.usageUpdatedAt != nil)

        // Stream drops, polls still answer (with the same reading the stream last carried).
        api.setUsage(.success(snapshot(0.2)))
        stream.drop()
        #expect(await waitUntil { store.freshness == .polling })
        #expect(await waitUntil { stream.attemptCount >= 2 })  // reconnects with backoff

        // Everything fails: offline, last usage kept.
        api.setUsage(.failure(URLError(.cannotConnectToHost)))
        #expect(await waitUntil { if case .offline = store.freshness { return true } else { return false } })
        #expect(store.usage?.windows.first?.utilization == 0.2)
        store.stop()
    }

    @Test func previewPerformsNoNetworkIO() async {
        let store = NotchStore.preview()
        #expect(store.freshness == .live)
        #expect(store.usage?.windows.count == 3)
        #expect(Set(store.usage!.windows.map(\.pace.status)).count == 3)
        #expect(store.cost?.days.count == 7)
        #expect(store.headlineMeter?.pace.status == .aggressive)
        store.start()
        store.panelDidOpen()
        store.refreshCost()
        try? await Task.sleep(nanoseconds: 100_000_000)
        #expect(store.freshness == .live)
        #expect(!store.costIsLoading)
        store.panelDidClose()
        store.stop()
    }
}
