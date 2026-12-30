import Foundation
import Testing

@testable import NotchCore

@Suite struct ProviderTests {
    /// What codex's server answers: no `learned`, `usedUnits` or `limitUnits`, and a window
    /// that has refilled since the reading.
    @Test func decodesCodexUsage() throws {
        let json = """
            {"usage":{"windows":[{"kind":"5h","label":"5-hour window","utilization":0,
            "resetsAt":null,"source":"reset","coverage":1,
            "pace":{"status":"safe","elapsed":0,"projected":null,"exhaustsInMs":null,"blurb":"a"}},
            {"kind":"week","label":"Weekly window","utilization":0.6,
            "resetsAt":"2027-01-03T00:00:00.000Z","source":"headers","coverage":1,
            "pace":{"status":"on-pace","elapsed":0.7,"projected":0.86,"exhaustsInMs":null,"blurb":"b"}}],
            "unavailable":null,"observedAt":"2026-12-30T11:00:00.000Z"}}
            """
        let usage = try JSONDecoder().decode(UsageResponse.self, from: Data(json.utf8)).usage
        #expect(usage.windows.map(\.kind) == ["5h", "week"])
        #expect(usage.windows[1].pace.status == .onPace)
        #expect(usage.windows[0].source == "reset")
    }

    @Test func eachProviderReadsItsOwnDigests() {
        let base = URL(string: "http://127.0.0.1:1")!
        #expect(APIClient(baseURL: base).provider == .claude)
        #expect(UsageProvider.claude.digestsPath == "/api/trends")
        #expect(UsageProvider.gpt.digestsPath == "/api/digests")
    }

    @Test func sumsUnpricedRequests() throws {
        let json = """
            {"digests":[{"date":"2026-12-30","requestCount":3,
            "tokens":{"input":1,"output":1,"cacheRead":1,"cacheCreation":0,"realInput":2},
            "cost":{"input":1,"output":1,"cacheWrite":0,"cacheRead":0,"total":2},
            "models":{"gpt-99":2,"gpt-6-luna":1},"unpricedRequests":2}]}
            """
        var digests = try JSONDecoder().decode(TrendsResponse.self, from: Data(json.utf8)).digests
        // Claude's digests carry no such field, which must read as none.
        digests.append(digest("2026-12-29", total: 1, requests: 1))
        let now = at("2026-12-30T15:00:00Z")
        let summary = try #require(CostAggregator.summarize(range: .last(days: 2), digests: digests, now: now))
        #expect(summary.unpricedRequests == 2)
        #expect(summary.requests == 4)
    }

    @Test func worseMeterWinsAcrossProviders() {
        let calm = meter("5h", util: 0.9, status: .safe)
        let hot = meter("5h", util: 0.2, status: .aggressive)
        #expect(UsageMath.isWorse(hot, than: calm))
        #expect(!UsageMath.isWorse(calm, than: hot))
        #expect(!UsageMath.isWorse(calm, than: calm))
    }
}
