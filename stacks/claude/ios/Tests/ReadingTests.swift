import Foundation
import NotchCore
import Testing
import UIKit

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
        #expect(fresh.inline == ["Week 95% left · $76.88", "Week 95% left", "95% left"])
        #expect(fresh.rectangular == ["5h 67% left", "Week 95% left", "Today $76.88"])
        #expect(fresh.circular == .init(percent: "95%", left: 0.95, staleTime: nil))
    }

    @Test func offlineShowsTheSavedReadingAndItsTime() throws {
        let stale = offline(try saved(usage: at(12, 15, 42), trends: at(12, 15, 42)))
        #expect(stale.footer == "as of 3:42 PM")
        #expect(
            stale.inline == [
                "Week 95% left as of 3:42 PM · $76.88", "Week 95% left as of 3:42 PM", "Week 95% left at 3:42 PM",
                "95% left at 3:42 PM", "95% at 3:42 PM",
            ])
        #expect(stale.rectangular == ["5h 67% · Week 95% left", "Today $76.88", "as of 3:42 PM"])
        #expect(stale.circular == .init(percent: "95%", left: 0.95, staleTime: "3:42 PM"))
    }

    @Test func nothingSavedShowsNoNumberAndNoTime() {
        let empty = offline(.empty)
        #expect(empty.footer == nil)
        #expect(empty.noGauges == "No reading yet")
        #expect(empty.inline == ["Claude · –"])
        #expect(empty.rectangular == ["Today –"])
        #expect(empty.circular == .init(percent: "–", left: nil, staleTime: nil))
    }

    @Test func aReadingFromAnotherDayShowsItsDate() throws {
        let old = offline(try saved(usage: at(11, 15, 42), trends: at(11, 15, 42)))
        #expect(old.footer == "as of Dec 11 3:42 PM")
        #expect(old.rectangular.last == "as of Dec 11 3:42 PM")
        #expect(old.circular.staleTime == "Dec 11")
        // Read on the 11th, so "today" is still the 11th's cost.
        #expect(old.inline.first == "Week 95% left as of Dec 11 · $9.45")
        #expect(old.inline.last == "95% on Dec 11")
    }
}

@Suite struct ReopeningTheApp {
    @Test func yesterdaysReadingIsNotShownAsCurrent() throws {
        let read = Readings.resolve(
            usage: try SampleReadings.usage(), trends: try SampleReadings.trends(), saved: .empty, now: at(11, 15, 42))
        #expect(text(read.asSaved).footer == "as of Dec 11 3:42 PM")
        #expect(text(Readings.empty.asSaved).footer == nil)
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

@Suite struct ControlCenter {
    @Test func aReadingAlwaysCarriesItsDateAndTime() throws {
        // Even a fresh one: iOS may leave it on screen long after it was read.
        let reading = try saved(usage: at(12, 15, 42), trends: at(12, 15, 42))
        #expect(text(reading).control == .init(title: "5h 67% left", readAt: "Dec 12 15:42", needle: 70))
        #expect(offline(reading).control == .init(title: "5h 67% left", readAt: "Dec 12 15:42", needle: nil))
        let yesterday = offline(try saved(usage: at(11, 0, 5), trends: at())).control
        #expect(yesterday == .init(title: "5h 67% left", readAt: "Dec 11 00:05", needle: nil))
        #expect(yesterday.icon == "dial-no-needle")
    }

    @Test func aFailedCostRequestKeepsTheNeedle() throws {
        let t = text(.resolve(usage: try SampleReadings.usage(), trends: nil, saved: .empty, now: at()))
        #expect(t.control.needle == 70)
    }

    @Test func showsThe5HourWindowWhenAnotherIsCloserToItsLimit() throws {
        var usage = try SampleReadings.usage()
        usage.windows[0].utilization = 0.2
        usage.windows[1].utilization = 0.97
        usage.windows.reverse()
        let t = text(.resolve(usage: usage, trends: nil, saved: .empty, now: at()))
        #expect(UsageMath.headline(usage.windows)?.kind == "week")
        #expect(t.control.title == "5h 80% left")
        #expect(t.control.needle == 80)
    }

    @Test func noFiveHourWindowShowsNoNumber() throws {
        var usage = try SampleReadings.usage()
        usage.windows.removeAll { $0.kind == "5h" }
        let t = text(.resolve(usage: usage, trends: nil, saved: .empty, now: at()))
        #expect(t.control == .init(title: "No 5h reading", readAt: nil, needle: nil))
    }

    @Test(arguments: [
        (0, 100), (0.04, 100), (0.06, 90), (0.33, 70), (0.5, 50), (0.9, 10), (0.94, 10), (0.96, 0), (1, 0), (1.3, 0),
    ])
    func theNeedlePointsAtTheNearestTenPercent(used: Double, step: Int) throws {
        var window = try SampleReadings.usage().windows[0]
        window.utilization = used
        #expect(ReadingText.needleStep(window) == step)
    }

    /// A wrong name would leave the button blank without failing the build.
    @Test func everyNeedleStepHasItsSymbol() {
        final class InThisBundle {}
        for needle in [nil] + stride(from: 0, through: 100, by: 10).map(Optional.some) {
            let icon = ReadingText.Control(title: "", needle: needle).icon
            #expect(UIImage(named: icon, in: Bundle(for: InThisBundle.self), with: nil)?.isSymbolImage == true, "\(icon)")
        }
    }

    @Test func nothingSavedShowsNoNumberAndNoTime() throws {
        #expect(offline(.empty).control == .init(title: "No reading yet", readAt: nil, needle: nil))
        let noWindows = UsageSnapshot(windows: [], unavailable: "Not measured", observedAt: nil)
        let t = text(.resolve(usage: noWindows, trends: nil, saved: .empty, now: at()))
        #expect(t.control == .init(title: "No 5h reading", readAt: nil, needle: nil))
    }
}

@Suite struct PercentLeftWording {
    @Test(arguments: [
        (0, "100%"), (0.004, "100%"), (0.33, "67%"), (0.9, "10%"), (0.958, "4.2%"), (0.9996, "0%"), (1, "0%"), (1.3, "0%"),
    ])
    func matchesNotchExceptThatZeroIsPlain(used: Double, shown: String) throws {
        var window = try SampleReadings.usage().windows[0]
        window.utilization = used
        #expect(ReadingText.percentLeft(window) == shown)
    }

    @Test func spentAndUntouchedWindowsPointTheNeedleAtEAndF() throws {
        var usage = try SampleReadings.usage()
        usage.windows = [usage.windows[0]]
        for (used, left) in [(1.2, 0.0), (0, 1)] {
            usage.windows[0].utilization = used
            let t = text(.resolve(usage: usage, trends: nil, saved: .empty, now: at()))
            #expect(t.circular.left == left)
        }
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

@Suite struct SendingToTheWatch {
    /// Through the dictionary WatchConnectivity carries, which must hold only simple values.
    private func delivered(_ state: PhoneState) throws -> PhoneState? {
        let message = state.message
        #expect(PropertyListSerialization.propertyList(message, isValidFor: .binary))
        return PhoneState(message: message)
    }

    @Test func carriesTheAddressAndAFreshReading() throws {
        let fresh = Readings.resolve(
            usage: try SampleReadings.usage(), trends: try SampleReadings.trends(), saved: .empty, now: at(12, 15, 42))
        let state = PhoneState(address: "https://mac.example.ts.net:8443", readings: fresh, sentAt: at())
        let arrived = try #require(try delivered(state))
        #expect(arrived == state)
        #expect(arrived.address == "https://mac.example.ts.net:8443")
        #expect(arrived.usage == fresh.usage)
        #expect(arrived.usage?.at == at(12, 15, 42))
        #expect(!arrived.usageFailed)
    }

    @Test func costsStayOnThePhone() throws {
        let state = PhoneState(address: nil, readings: try saved(usage: at(), trends: at()), sentAt: at())
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any]
        #expect(Set(try #require(json).keys) == ["usage", "usageFailed", "sentAt"])
    }

    @Test func aFailedRequestSendsTheSavedReadingWithItsOwnTime() throws {
        let stale = Readings.resolve(
            usage: nil, trends: nil, saved: try saved(usage: at(11, 15, 42), trends: at()), now: at())
        let arrived = try delivered(PhoneState(address: "http://127.0.0.1:8788", readings: stale, sentAt: at()))
        #expect(arrived?.usageFailed == true)
        #expect(arrived?.usage?.at == at(11, 15, 42))
    }

    @Test func nothingSavedStillSendsTheAddress() throws {
        let state = PhoneState(address: "http://127.0.0.1:8788", readings: Readings.empty.asSaved, sentAt: at())
        #expect(try delivered(state)?.address == "http://127.0.0.1:8788")
        #expect(try delivered(state)?.usage == nil)
    }

    @Test func otherMessagesAreNotMistakenForAState() {
        #expect(PhoneState(message: [:]) == nil)
        #expect(PhoneState(message: PhoneState.request) == nil)
        #expect(PhoneState(message: ["phoneState": Data("{}".utf8)]) == nil)
        #expect(PhoneState.isRequest(PhoneState.request))
        #expect(!PhoneState.isRequest([:]))
    }
}

@Suite struct ReadingForTheWatch {
    @Test func usageAloneIsSavedAndLeavesTheCostsAlone() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ReadingStore(folder: folder)
        let up = FakeServer(usageAnswer: try SampleReadings.usage(), trendsAnswer: try SampleReadings.trends())
        _ = await store.load(from: up, now: { at(12, 14, 10) })

        let answered = await store.loadUsage(from: FakeServer(usageAnswer: try SampleReadings.usage()), now: { at() })
        #expect(!answered.readings.usageFailed)
        #expect(store.saved.usage?.at == at())
        #expect(store.saved.trends?.at == at(12, 14, 10))

        let failed = await store.loadUsage(from: FakeServer(), now: { at(12, 19) })
        #expect(failed.error == "Server unreachable")
        #expect(failed.readings.usageStaleSince == at())
    }
}
