import Foundation
import Testing

@testable import NotchCore

func fixtureData(_ name: String) throws -> Data {
    // Tests/NotchCoreTests/PureTests.swift -> notch/Fixtures
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Fixtures").appendingPathComponent(name)
    return try Data(contentsOf: url)
}

func at(_ iso: String) -> Date { UsageMath.parseDate(iso)! }

func digest(_ date: String, total: Double, requests: Int, realInput: Double = 100, cacheRead: Double = 50,
            output: Double = 10, models: [String: Int] = [:]) -> DayDigest {
    DayDigest(
        date: date, requestCount: requests,
        tokens: DigestTokens(input: 1, output: output, cacheRead: cacheRead, cacheCreation: 0, realInput: realInput),
        cost: CostBreakdown(input: 0, output: 0, cacheWrite: 0, cacheRead: 0, total: total), models: models)
}

func meter(_ kind: String, util: Double, status: PaceStatus, projected: Double? = nil, resetsAt: String? = nil)
    -> UsageWindowMeter
{
    UsageWindowMeter(
        kind: kind, label: kind, utilization: util, resetsAt: resetsAt, source: "live", learned: nil,
        usedUnits: nil, limitUnits: nil, coverage: 1,
        pace: UsagePace(status: status, elapsed: 0.5, projected: projected, exhaustsInMs: nil, blurb: ""))
}

@Suite struct DayKeyTests {
    @Test func shiftsAcrossMonthAndYear() {
        #expect(DayKey.shift("2026-03-01", by: -1) == "2026-02-28")
        #expect(DayKey.shift("2024-03-01", by: -1) == "2024-02-29")
        #expect(DayKey.shift("2026-12-31", by: 1) == "2027-01-01")
        #expect(DayKey.shift("nope", by: 1) == nil)
    }

    @Test func validates() {
        #expect(DayKey.isValid("2026-12-12"))
        #expect(!DayKey.isValid("2026-02-30"))
        #expect(!DayKey.isValid("2026-2-3"))
        #expect(!DayKey.isValid("2026/12/12"))
        #expect(!DayKey.isValid("2026-12-1x"))
    }

    @Test func enumeratesInclusive() {
        #expect(DayKey.enumerate(from: "2026-12-30", through: "2027-01-02") == ["2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02"])
        #expect(DayKey.enumerate(from: "2026-12-12", through: "2026-12-11").isEmpty)
        #expect(DayKey.enumerate(from: "2026-12-01", through: "2026-12-12", limit: 3) == ["2026-12-10", "2026-12-11", "2026-12-12"])
    }

    @Test func todayUsesEasternNotUTC() {
        // 03:30Z on Dec 12 is still Dec 11 at 22:30 EST.
        #expect(DayKey.today(now: at("2026-12-12T03:30:00Z")) == "2026-12-11")
        #expect(DayKey.today(now: at("2026-12-12T05:30:00Z")) == "2026-12-12")
        // Summer: 03:30Z is 23:30 EDT the day before; 04:30Z is the new day.
        #expect(DayKey.today(now: at("2026-07-01T03:30:00Z")) == "2026-06-30")
        #expect(DayKey.today(now: at("2026-07-01T04:30:00Z")) == "2026-07-01")
    }

    @Test func distance() {
        #expect(DayKey.distance(from: "2026-12-05", to: "2026-12-12") == 7)
        #expect(DayKey.distance(from: "2026-12-12", to: "2026-12-05") == -7)
    }
}

@Suite struct FormatTests {
    @Test func usd() {
        #expect(Format.usd(76.74) == "$76.74")
        #expect(Format.usd(0.5) == "$0.50")
        #expect(Format.usd(1234) == "$1.2K")
        #expect(Format.usd(12_345) == "$12K")
        #expect(Format.usd(1_500_000) == "$1.5M")
        #expect(Format.usd(1000) == "$1K")
    }

    @Test func tokens() {
        #expect(Format.tokens(152_470_317) == "152M")
        #expect(Format.tokens(852_789) == "853K")
        #expect(Format.tokens(19_809) == "20K")
        #expect(Format.tokens(1_234) == "1.2K")
        #expect(Format.tokens(999) == "999")
        #expect(Format.tokens(999_700) == "1M")
        #expect(Format.tokens(0) == "0")
    }

    @Test func percentAndDuration() {
        #expect(Format.percent(0.9719) == "97%")
        #expect(Format.percent(0) == "0%")
        #expect(Format.duration(ms: 3 * 3_600_000 + 3 * 60_000) == "3h 3m")
        #expect(Format.duration(ms: (4 * 24 + 20) * 3_600_000) == "4d 20h")
        #expect(Format.duration(ms: 30_000) == "<1m")
    }
}

@Suite struct UsageMathTests {
    @Test func expectedEmptyInterpolates() {
        let now = at("2026-12-12T12:00:00Z")
        // 50% used, projecting 150% by a reset 10h out: crosses 100% a third of the way... (1-.5)/(1.5-.5)=0.5
        let w = meter("5h", util: 0.5, status: .aggressive, projected: 1.5, resetsAt: "2026-12-12T22:00:00.000Z")
        #expect(UsageMath.expectedEmpty(w, now: now) == at("2026-12-12T17:00:00Z"))
    }

    @Test func expectedEmptyNilCases() {
        let now = at("2026-12-12T12:00:00Z")
        let reset = "2026-12-12T22:00:00.000Z"
        #expect(UsageMath.expectedEmpty(meter("a", util: 0.5, status: .safe, projected: 0.9, resetsAt: reset), now: now) == nil)
        #expect(UsageMath.expectedEmpty(meter("a", util: 0.5, status: .safe, projected: nil, resetsAt: reset), now: now) == nil)
        #expect(UsageMath.expectedEmpty(meter("a", util: 0.5, status: .safe, projected: 1.5, resetsAt: nil), now: now) == nil)
        #expect(UsageMath.expectedEmpty(meter("a", util: 0.5, status: .safe, projected: 1.5, resetsAt: "2026-12-12T11:00:00Z"), now: now) == nil)
    }

    @Test func headlineRanksStatusThenAllowanceLeft() {
        let safeHigh = meter("a", util: 0.95, status: .safe)
        let onPace = meter("b", util: 0.30, status: .onPace)
        let aggLow = meter("c", util: 0.20, status: .aggressive)
        let aggHigh = meter("d", util: 0.60, status: .aggressive)
        let out = meter("e", util: 1.0, status: .exhausted)
        #expect(UsageMath.headline([]) == nil)
        #expect(UsageMath.headline([safeHigh, onPace])?.kind == "b")
        #expect(UsageMath.headline([safeHigh, onPace, aggLow, aggHigh])?.kind == "d")
        #expect(UsageMath.headline([aggHigh, out, onPace])?.kind == "e")
        #expect(UsageMath.headline([aggLow, aggHigh])?.kind == "d")
    }
}

@Suite struct DecodingTests {
    @Test func usageFixture() throws {
        let r = try JSONDecoder().decode(UsageResponse.self, from: fixtureData("usage.json"))
        #expect(r.usage.windows.map(\.kind) == ["5h", "week", "weekFable"])
        #expect(r.usage.windows[0].pace.status == .onPace)
        #expect(r.usage.windows[1].pace.status == .aggressive)
        #expect(r.usage.windows[0].learned == nil)
    }

    @Test func trendsFixtureIgnoresUnknownKeys() throws {
        let r = try JSONDecoder().decode(TrendsResponse.self, from: fixtureData("trends-7d.json"))
        #expect(!r.digests.isEmpty)
        #expect(r.digests.allSatisfy { DayKey.isValid($0.date) })
        #expect(r.digests.last!.models["claude-opus-5-5"] != nil)
    }

    @Test func missingOptionalsDecode() throws {
        let json = #"{"usage":{"windows":[{"kind":"5h","label":"x","utilization":0.1,"source":"live","coverage":1,"pace":{"status":"safe","elapsed":0.1,"blurb":"b"},"extra":1}]}}"#
        let r = try JSONDecoder().decode(UsageResponse.self, from: Data(json.utf8))
        #expect(r.usage.windows[0].resetsAt == nil)
        #expect(r.usage.windows[0].pace.projected == nil)
        #expect(r.usage.unavailable == nil)
    }
}

@Suite struct AggregationTests {
    let now = at("2026-12-12T17:00:00Z")  // Dec 12 in Eastern

    @Test func windows() {
        #expect(CostAggregator.window(for: .today, now: now)! == ("2026-12-12", "2026-12-12"))
        #expect(CostAggregator.window(for: .last(days: 7), now: now)! == ("2026-12-06", "2026-12-12"))
        #expect(CostAggregator.window(for: .last(days: 0), now: now)! == ("2026-12-12", "2026-12-12"))
        #expect(CostAggregator.window(for: .custom(from: "2026-12-01", to: "2026-12-20"), now: now)! == ("2026-12-01", "2026-12-12"))
        #expect(CostAggregator.window(for: .custom(from: "2026-12-10", to: "2026-12-01"), now: now) == nil)
        #expect(CostAggregator.window(for: .custom(from: "2026-12-20", to: "2026-12-21"), now: now) == nil)
        #expect(CostAggregator.window(for: .custom(from: "bad", to: "2026-12-01"), now: now) == nil)
    }

    @Test func daysToFetch() {
        #expect(CostAggregator.daysToFetch(for: .today, now: now) == 1)
        #expect(CostAggregator.daysToFetch(for: .last(days: 30), now: now) == 30)
        #expect(CostAggregator.daysToFetch(for: .last(days: 9999), now: now) == 365)
        #expect(CostAggregator.daysToFetch(for: .custom(from: "2026-12-05", to: "2026-12-07"), now: now) == 8)
        #expect(CostAggregator.daysToFetch(for: .custom(from: "2020-01-01", to: "2026-12-07"), now: now) == 365)
    }

    @Test func sumsPadsAndSlices() throws {
        let digests = [
            digest("2026-12-04", total: 99, requests: 99),  // outside the custom window
            digest("2026-12-10", total: 10, requests: 4, realInput: 200, cacheRead: 100, output: 20,
                   models: ["a": 3, "b": 1]),
            digest("2026-12-12", total: 5.5, requests: 6, realInput: 100, cacheRead: 100, output: 5,
                   models: ["b": 5, "c": 1]),
        ]
        let s = try #require(CostAggregator.summarize(range: .custom(from: "2026-12-09", to: "2026-12-12"), digests: digests, now: now))
        #expect(s.cost.total == 15.5)
        #expect(s.requests == 10)
        #expect(s.realInputTokens == 300)
        #expect(s.outputTokens == 25)
        #expect(s.cacheHitRatio == 200.0 / 300.0)
        #expect(s.days.map(\.date) == ["2026-12-09", "2026-12-10", "2026-12-11", "2026-12-12"])
        #expect(s.days.map(\.total) == [0, 10, 0, 5.5])
        #expect(s.models.map(\.id) == ["b", "a", "c"])
        #expect(s.models.map(\.requests) == [6, 3, 1])
    }

    @Test func emptyIsZeroNotNaN() throws {
        let s = try #require(CostAggregator.summarize(range: .last(days: 3), digests: [], now: now))
        #expect(s.cacheHitRatio == 0)
        #expect(s.days.count == 3)
        #expect(s.cost == .zero)
    }

    @Test func fixtureTotalMatchesRawSum() throws {
        let r = try JSONDecoder().decode(TrendsResponse.self, from: fixtureData("trends-7d.json"))
        let last = r.digests.last!.date
        // Evaluate "now" as noon Eastern on the last digest's day.
        let noon = at("\(last)T17:00:00Z")
        let s = try #require(CostAggregator.summarize(range: .last(days: 7), digests: r.digests, now: noon))
        #expect(abs(s.cost.total - r.digests.reduce(0) { $0 + $1.cost.total }) < 1e-9)
        #expect(s.days.count == 7)
    }
}

@Suite struct SSEParserTests {
    @Test func parsesSnapshotHeartbeatAndMultiline() {
        var p = SSEParser()
        #expect(p.feed(line: "event: snapshot") == nil)
        #expect(p.feed(line: #"data: {"a":1}"#) == nil)
        #expect(p.feed(line: "") == SSEEvent(name: "snapshot", data: #"{"a":1}"#))
        #expect(p.feed(line: ": keep-alive") == nil)
        #expect(p.feed(line: "") == nil)
        #expect(p.feed(line: "event: update\r") == nil)
        #expect(p.feed(line: "data: x\r") == nil)
        #expect(p.feed(line: "data: y\r") == nil)
        #expect(p.feed(line: "\r") == SSEEvent(name: "update", data: "x\ny"))
    }
}

@Suite struct LifecycleTextTests {
    @Test func linesCarryTimePidAndEvent() {
        let line = LifecycleText.line("launch", at: Date(timeIntervalSince1970: 0), pid: 42)
        #expect(line == "1970-01-01T00:00:00.000Z [42] launch\n")
    }

    @Test func fourCharacterCodes() {
        #expect(LifecycleText.code("quit") == 0x7175_6974)
        #expect(LifecycleText.code("why?") == 0x7768_793F)
    }

    @Test func namesQuitReasons() {
        #expect(LifecycleText.quitReason(appleEventReason: LifecycleText.code("shut")) == "shutdown")
        #expect(LifecycleText.quitReason(appleEventReason: LifecycleText.code("rlgo")) == "logout")
        #expect(LifecycleText.quitReason(appleEventReason: LifecycleText.code("rrst")) == "restart (asked to confirm)")
        #expect(LifecycleText.quitReason(appleEventReason: nil).hasPrefix("quit Apple Event from another process"))
        #expect(LifecycleText.quitReason(appleEventReason: LifecycleText.code("zzzz")).hasSuffix("'zzzz'"))
    }

    @Test func namesSignals() {
        #expect(LifecycleText.signalName(15) == "SIGTERM")
        #expect(LifecycleText.signalName(2) == "SIGINT")
        #expect(LifecycleText.signalName(1) == "SIGHUP")
        #expect(LifecycleText.signalName(9) == "signal 9")
    }
}

@Suite struct MeterTextTests {
    @Test func leftIsWhatIsNotUsedAndStaysOnTheDial() {
        #expect(abs(MeterText.left(meter("5h", util: 0.33, status: .safe)) - 0.67) < 1e-9)
        #expect(MeterText.left(meter("5h", util: 1.2, status: .exhausted)) == 0)
        #expect(MeterText.projectedLeft(meter("5h", util: 0.3, status: .aggressive, projected: 1.4)) == 0)
        #expect(MeterText.projectedLeft(meter("5h", util: 0.3, status: .safe)) == nil)
    }

    @Test func digitsGainADecimalUnderTen() {
        #expect(MeterText.remainingDigits(meter("5h", util: 0, status: .safe)) == "100")
        #expect(MeterText.remainingDigits(meter("5h", util: 0.33, status: .safe)) == "67")
        #expect(MeterText.remainingDigits(meter("5h", util: 0.958, status: .safe)) == "4.2")
        #expect(MeterText.remainingDigits(meter("5h", util: 1.2, status: .exhausted)) == "0.0")
    }

    @Test func lampLightsNearEmptyOnly() {
        #expect(!MeterText.isLow(meter("5h", util: 0.85, status: .safe)))
        #expect(MeterText.isLow(meter("5h", util: 0.95, status: .safe)))
    }
}
