import Foundation
import NotchCore
import Testing

// Times are printed in the phone's own zone, so every test pins New York.
private let newYork = TimeZone(identifier: "America/New_York")!

/// A December 2026 time in New York: 6:00 PM on the 12th unless told otherwise.
private func at(_ day: Int = 12, _ hour: Int = 18, _ minute: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = newYork
    return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private func saved(usage: Date, trends: Date) throws -> Readings {
    Readings(
        usage: Saved(value: try SampleReadings.usage(), at: usage),
        trends: Saved(value: try SampleReadings.trends(), at: trends))
}

private func text(_ readings: Readings) -> ReadingText {
    ReadingText(readings: readings, now: at(), timeZone: newYork)
}

private func offline(_ saved: Readings) -> ReadingText {
    text(.resolve(usage: nil, trends: nil, saved: saved, now: at()))
}

@Suite struct EachSize {
    @Test func onlineShowsTheFreshReadingAndNoAge() throws {
        // The older saved reading must not leak into a fresh one.
        let old = try saved(usage: at(11), trends: at(11))
        let fresh = text(
            .resolve(usage: try SampleReadings.usage(), trends: try SampleReadings.trends(), saved: old, now: at()))
        #expect(fresh.footer == "updated 6:00 PM")
        #expect(fresh.inline == ["Week 5% · $76.88", "Week 5%"])
        #expect(fresh.rectangular == ["5h 33%", "Week 5%", "Today $76.88"])
        #expect(fresh.circular == .init(percent: "5%", fraction: 0.05, staleTime: nil))
    }

    @Test func offlineShowsTheSavedReadingAndItsTime() throws {
        let stale = offline(try saved(usage: at(12, 15, 42), trends: at(12, 15, 42)))
        #expect(stale.footer == "as of 3:42 PM")
        #expect(
            stale.inline == [
                "Week 5% as of 3:42 PM · $76.88", "Week 5% as of 3:42 PM", "Week 5% at 3:42 PM", "5% at 3:42 PM",
            ])
        #expect(stale.rectangular == ["5h 33% · Week 5%", "Today $76.88", "as of 3:42 PM"])
        #expect(stale.circular == .init(percent: "5%", fraction: 0.05, staleTime: "3:42 PM"))
    }

    @Test func nothingSavedShowsNoNumberAndNoTime() {
        let empty = offline(.empty)
        #expect(empty.footer == nil)
        #expect(empty.noGauges == "No reading yet")
        #expect(empty.inline == ["Claude · –"])
        #expect(empty.rectangular == ["Today –"])
        #expect(empty.circular == .init(percent: "–", fraction: 0, staleTime: nil))
    }

    @Test func aReadingFromAnotherDayShowsItsDate() throws {
        let old = offline(try saved(usage: at(11, 15, 42), trends: at(11, 15, 42)))
        #expect(old.footer == "as of Dec 11 3:42 PM")
        #expect(old.rectangular.last == "as of Dec 11 3:42 PM")
        #expect(old.circular.staleTime == "Dec 11")
        // Read on the 11th, so "today" is still the 11th's cost.
        #expect(old.inline.first == "Week 5% as of Dec 11 · $9.45")
        #expect(old.inline.last == "5% on Dec 11")
    }
}

@Suite struct OneRequestFails {
    @Test func costFailedMarksEverySizeButCircular() throws {
        let mixed = try saved(usage: at(12, 15, 42), trends: at(12, 14, 10))
        let t = text(.resolve(usage: try SampleReadings.usage(), trends: nil, saved: mixed, now: at()))
        #expect(t.circular.staleTime == nil)
        #expect(t.footer == "as of 2:10 PM")
        #expect(t.rectangular.last == "as of 2:10 PM")
        #expect(t.inline.allSatisfy { $0.contains("2:10 PM") })
    }

    @Test func usageFailedMarksEverySize() throws {
        let mixed = try saved(usage: at(12, 15, 42), trends: at(12, 14, 10))
        let t = text(.resolve(usage: nil, trends: try SampleReadings.trends(), saved: mixed, now: at()))
        #expect(t.circular.staleTime == "3:42 PM")
        #expect(t.footer == "as of 3:42 PM")
        #expect(t.rectangular.last == "as of 3:42 PM")
        #expect(t.inline.allSatisfy { $0.contains("3:42 PM") })
    }

    @Test func bothFailedUsesTheOlderTime() throws {
        let t = offline(try saved(usage: at(12, 15, 42), trends: at(12, 14, 10)))
        #expect(t.footer == "as of 2:10 PM")
        #expect(t.circular.staleTime == "3:42 PM")
    }
}

@Suite struct Details {
    @Test func costCoversTodayAndSevenDays() throws {
        let readings = try saved(usage: at(), trends: at())
        #expect(readings.cost(.today)?.requests == 1043)
        #expect(readings.cost(.last(days: 7))?.requests == 1232)
        #expect(Format.usd(readings.cost(.last(days: 7))!.cost.total) == "$86.34")
    }

    @Test func resetTimeIsHiddenOncePast() throws {
        let windows = try SampleReadings.usage().windows
        let t = text(.empty)
        #expect(t.reset(windows[0]) == nil)
        #expect(t.reset(windows[1]) == "resets in 6d 13h")
    }

    @Test func addressIsTidiedAndChecked() {
        #expect(ServerAddress.parse(" https://mac.tail.ts.net:8443// ")?.absoluteString == "https://mac.tail.ts.net:8443")
        #expect(ServerAddress.parse("http://127.0.0.1:8788")?.absoluteString == "http://127.0.0.1:8788")
        for bad in ["", "mac.tail.ts.net:8443", "ftp://mac", "https://", "not an address"] {
            #expect(ServerAddress.parse(bad) == nil, "\(bad)")
        }
    }
}

/// Answers like the server, or fails where the answer is nil.
private struct FakeServer: NotchAPI {
    var usageAnswer: UsageSnapshot?
    var trendsAnswer: [DayDigest]?

    func usage() async throws -> UsageSnapshot {
        guard let usageAnswer else { throw URLError(.cannotConnectToHost) }
        return usageAnswer
    }

    func trends(days: Int) async throws -> [DayDigest] {
        guard let trendsAnswer else { throw APIError.http(500) }
        return trendsAnswer
    }
}

@Suite struct Saving {
    private func withStore(_ body: (ReadingStore) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(ReadingStore(folder: folder))
    }

    @Test func aReadingSurvivesTheServerGoingAway() async throws {
        try await withStore { store in
            let up = FakeServer(usageAnswer: try SampleReadings.usage(), trendsAnswer: try SampleReadings.trends())
            let first = await store.load(from: up, now: { at(12, 15, 42) })
            #expect(first.error == nil)
            #expect(first.readings.staleSince == nil)

            let second = await store.load(from: FakeServer(), now: { at() })
            #expect(second.error == "Server unreachable")
            #expect(second.readings.staleSince == at(12, 15, 42))
            #expect(second.readings.usage == first.readings.usage)
            #expect(second.readings.trends == first.readings.trends)
        }
    }

    @Test func oneFailureKeepsTheOtherHalfsSavedTime() async throws {
        try await withStore { store in
            let up = FakeServer(usageAnswer: try SampleReadings.usage(), trendsAnswer: try SampleReadings.trends())
            _ = await store.load(from: up, now: { at(12, 14, 10) })
            let half = await store.load(
                from: FakeServer(usageAnswer: try SampleReadings.usage()), now: { at(12, 15, 42) })
            #expect(half.error == "Server error (500)")
            #expect(store.saved.usage?.at == at(12, 15, 42))
            #expect(store.saved.trends?.at == at(12, 14, 10))
        }
    }

    @Test func noAddressAndNothingSavedIsEmpty() async throws {
        try await withStore { store in
            let result = await store.load()
            #expect(result.readings.isEmpty)
            #expect(result.error == "Set the server's address first")
        }
    }
}
