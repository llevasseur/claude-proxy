import Foundation
import NotchCore
import Testing

// Times are printed in the watch's own zone, so every test pins New York.
private let newYork = TimeZone(identifier: "America/New_York")!

/// A December 2026 time in New York: 6:00 PM on the 12th unless told otherwise.
private func at(_ day: Int = 12, _ hour: Int = 18, _ minute: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = newYork
    return calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

/// The sample answer with this much of the 5-hour window used, to tell readings apart.
private func usage(used: Double = 0.33) throws -> UsageSnapshot {
    var usage = try SampleReadings.usage()
    usage.windows[0].utilization = used
    return usage
}

private func phone(
    used: Double = 0.33, readAt: Date?, failed: Bool = false, address: String? = nil, sentAt: Date = at()
) throws -> PhoneState {
    var readings = Readings.empty
    readings.usage = try readAt.map { Saved(value: try usage(used: used), at: $0) }
    readings.usageFailed = failed
    return PhoneState(address: address, readings: readings, sentAt: sentAt)
}

private func text(_ reading: WatchReading, now: Date = at()) -> WatchText {
    WatchText(reading: reading, now: now, timeZone: newYork)
}

/// Answers like the server, or fails with no answer.
private struct FakeServer: NotchAPI {
    var answer: UsageSnapshot?

    func usage() async throws -> UsageSnapshot {
        guard let answer else { throw URLError(.cannotConnectToHost) }
        return answer
    }

    func trends(days: Int) async throws -> [DayDigest] { throw URLError(.cannotConnectToHost) }
}

private func withStore(_ body: (ReadingStore) async throws -> Void) async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    try await body(ReadingStore(folder: folder))
}

@Suite struct ChoosingTheRoute {
    @Test func theMacsOwnAnswerWinsEvenOverANewerOneFromTheIPhone() async throws {
        try await withStore { store in
            store.save(phone: try phone(used: 0.9, readAt: at(12, 18, 1)))
            let reading = await store.loadWatchReading(from: FakeServer(answer: try usage(used: 0.2)), now: { at() })
            #expect(reading.route == .direct)
            #expect(text(reading).fiveHour.percent == "80%")
            #expect(text(reading).route == "Direct from your Mac")
            #expect(store.saved.usage?.at == at())
        }
    }

    @Test func theIPhonesReadingIsUsedWhenTheMacDoesNotAnswer() async throws {
        try await withStore { store in
            store.save(phone: try phone(used: 0.9, readAt: at(12, 17, 58)))
            let reading = await store.loadWatchReading(from: FakeServer(), now: { at() })
            #expect(reading.route == .phone)
            #expect(text(reading).fiveHour.percent == "10%")
            #expect(text(reading).route == "Sent by your iPhone")
            #expect(text(reading).time == "as of 5:58 PM")
        }
    }

    @Test func withoutAnAddressTheIPhonesReadingIsUsed() async throws {
        try await withStore { store in
            store.save(phone: try phone(readAt: at()))
            #expect(await store.loadWatchReading(from: nil).route == .phone)
        }
    }

    @Test func theNewerSavedReadingWinsWhenNeitherAnswers() async throws {
        try await withStore { store in
            _ = await store.loadWatchReading(from: FakeServer(answer: try usage(used: 0.2)), now: { at(12, 16) })
            store.save(phone: try phone(used: 0.9, readAt: at(12, 15), failed: true))
            let own = await store.loadWatchReading(from: FakeServer(), now: { at() })
            #expect(own.route == .savedDirect)
            #expect(text(own).route == "Saved, from your Mac")
            #expect(text(own).fiveHour.percent == "80%")
            #expect(!text(own).isCurrent)

            store.save(phone: try phone(used: 0.9, readAt: at(12, 17), failed: true))
            #expect(store.savedWatchReading.route == .phone)
        }
    }

    @Test func anOlderMessageArrivingLateIsIgnored() async throws {
        try await withStore { store in
            let newer = try phone(readAt: at(12, 17), address: "https://new.example", sentAt: at(12, 17))
            #expect(store.save(phone: newer))
            #expect(!store.save(phone: try phone(readAt: at(12, 16), address: "https://old.example", sentAt: at(12, 16))))
            #expect(store.phone == newer)
        }
    }
}

@Suite struct OldReadings {
    private func expectOld(_ t: WatchText, time: String) {
        for dial in [t.fiveHour, t.week, t.fable] {
            #expect(dial.percent != nil)
            #expect(dial.meter == nil, "no needle and no color")
        }
        #expect(t.time == time)
        #expect(t.widgetTime == time)
    }

    @Test func aReadingFromTodayShowsItsTime() throws {
        expectOld(text(.choose(own: .empty, phone: try phone(readAt: at(12, 15, 42), failed: true))), time: "as of 3:42 PM")
    }

    @Test func aReadingFromAnotherDayShowsItsDate() throws {
        expectOld(
            text(.choose(own: .empty, phone: try phone(readAt: at(11, 15, 42), failed: true))), time: "as of Dec 11 3:42 PM")
    }

    @Test func theIPhonesFailedRequestMakesEvenANewReadingOld() throws {
        expectOld(text(.choose(own: .empty, phone: try phone(readAt: at(12, 17, 59), failed: true))), time: "as of 5:59 PM")
    }

    @Test func theIPhonesReadingGoesOldAfterFifteenMinutes() throws {
        let reading = WatchReading.choose(own: .empty, phone: try phone(readAt: at(12, 17, 0)))
        let before = text(reading, now: at(12, 17, 14))
        #expect(before.isCurrent)
        #expect(before.week.meter?.kind == "week")
        // Current, but it came the long way, so the widget says when it was read.
        #expect(before.widgetTime == "as of 5:00 PM")
        expectOld(text(reading, now: at(12, 17, 15)), time: "as of 5:00 PM")
    }

    @Test func aDirectReadingGoesOldAfterAnHour() throws {
        var own = Readings.empty
        own.usage = Saved(value: try usage(), at: at(12, 17, 0))
        let reading = WatchReading.choose(own: own, phone: nil)
        let before = text(reading, now: at(12, 17, 59))
        #expect(before.isCurrent)
        #expect(before.widgetTime == nil)
        expectOld(text(reading, now: at(12, 18, 0)), time: "as of 5:00 PM")
        #expect(text(reading.asOld).route == "Saved, from your Mac")
        expectOld(text(reading.asOld, now: at(12, 17, 1)), time: "as of 5:00 PM")
    }
}

@Suite struct TheWidgetsTimeline {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = newYork
        return calendar
    }

    @Test func anOldReadingGainsItsDateAtMidnight() throws {
        let reading = WatchReading.choose(own: .empty, phone: try phone(readAt: at(12, 15, 42), failed: true))
        #expect(text(reading, now: at(12, 23, 50)).widgetTime == "as of 3:42 PM")
        #expect(reading.redraws(after: at(12, 23, 50), calendar: calendar) == [at(13, 0)])
        #expect(text(reading, now: at(13, 0)).widgetTime == "as of Dec 12 3:42 PM")
    }

    @Test func aCurrentReadingAlsoTurnsOld() throws {
        let reading = WatchReading.choose(own: .empty, phone: try phone(readAt: at(12, 18)))
        #expect(reading.redraws(after: at(12, 18), calendar: calendar) == [at(12, 18, 15), at(13, 0)])
        let late = WatchReading.choose(own: .empty, phone: try phone(readAt: at(12, 23, 55)))
        #expect(late.redraws(after: at(12, 23, 55), calendar: calendar) == [at(13, 0), at(13, 0, 10)])
    }

    @Test func nothingSavedNeedsNoRedraw() {
        #expect(WatchReading.empty.redraws(after: at(), calendar: calendar).isEmpty)
    }
}

@Suite struct MissingReadings {
    @Test func nothingSavedShowsNoNumberAndNoTime() async throws {
        try await withStore { store in
            let t = text(await store.loadWatchReading(from: FakeServer(), now: { at() }))
            for dial in [t.fiveHour, t.week, t.fable] { #expect(dial.percent == nil && dial.meter == nil) }
            #expect(t.time == nil && t.widgetTime == nil && t.route == nil)
            #expect(t.noFiveHour == "No reading yet")
        }
    }

    @Test func anAddressWithNoReadingShowsNoNumberAndNoTime() throws {
        let t = text(.choose(own: .empty, phone: try phone(readAt: nil, address: "https://mac.example")))
        #expect(t.fiveHour.percent == nil && t.time == nil && t.route == nil)
    }

    @Test func aMissing5hWindowNeverBorrowsAnothersNumber() async throws {
        try await withStore { store in
            var answer = try SampleReadings.usage()
            answer.windows.removeAll { $0.kind == "5h" }
            answer.windows[0].utilization = 0.4
            let t = text(await store.loadWatchReading(from: FakeServer(answer: answer), now: { at() }))
            #expect(t.fiveHour == .init(kind: "5h", name: "5h"))
            #expect(t.fiveHour.spoken == "5h, no reading")
            #expect(t.noFiveHour == "No 5h reading")
            #expect(t.week.percent == "60%")
            #expect(t.week.meter != nil)
        }
    }

    @Test func dialsKeepTheirPlacesWhateverOrderTheServerUses() throws {
        var answer = try usage(used: 0.2)
        answer.windows.reverse()
        var own = Readings.empty
        own.usage = Saved(value: answer, at: at())
        let t = text(.choose(own: own, phone: nil))
        #expect([t.fiveHour, t.week, t.fable].map(\.percent) == ["80%", "95%", "95%"])
    }
}
