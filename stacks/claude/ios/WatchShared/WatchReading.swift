import Foundation
import NotchCore

/// The reading the watch shows, and how it got here.
struct WatchReading: Equatable, Sendable {
    enum Route: Equatable, Sendable {
        /// The watch asked the Mac, and the Mac answered.
        case direct
        /// The iPhone read it and sent it over.
        case phone
        /// The watch read it from the Mac earlier. The Mac did not answer this time.
        case savedDirect
    }

    var usage: Saved<UsageSnapshot>?
    var route: Route?
    /// The reading looks current until this time. Nil when it is already old.
    var currentUntil: Date?

    static let empty = WatchReading()

    /// watchOS may not refresh the widget for an hour. A number older than that must not look
    /// current.
    static let directLasts: TimeInterval = 60 * 60
    /// Shorter: the Mac just failed to answer the watch, and may be off since the iPhone read it.
    static let phoneLasts: TimeInterval = 15 * 60

    func isCurrent(at now: Date) -> Bool { currentUntil.map { now < $0 } ?? false }

    /// When the widget must be drawn again even if nothing new arrives: as the reading turns old, and
    /// at midnight, when an old one gains its date.
    func redraws(after now: Date, calendar: Calendar = .current) -> [Date] {
        guard usage != nil else { return [] }
        let midnight = calendar.nextDate(after: now, matching: DateComponents(hour: 0), matchingPolicy: .nextTime)
        return [currentUntil, midnight].compactMap { $0 }.filter { $0 > now }.sorted()
    }

    /// The same reading marked old, for showing it again before anything has answered.
    var asOld: WatchReading { WatchReading(usage: usage, route: route == .direct ? .savedDirect : route) }

    /// The Mac's own answer wins. Without one, the newest reading does: the iPhone's or the watch's.
    static func choose(own: Readings, phone: PhoneState?) -> WatchReading {
        if let usage = own.usage, !own.usageFailed {
            return WatchReading(usage: usage, route: .direct, currentUntil: usage.at.addingTimeInterval(directLasts))
        }
        if let phone, let sent = phone.usage, sent.at >= own.usage?.at ?? .distantPast {
            return WatchReading(
                usage: sent, route: .phone,
                currentUntil: phone.usageFailed ? nil : sent.at.addingTimeInterval(phoneLasts))
        }
        return own.usage.map { WatchReading(usage: $0, route: .savedDirect) } ?? .empty
    }
}

/// The watch's own app group holds its direct readings in the iPhone's file format, plus the last
/// thing the iPhone sent.
extension ReadingStore {
    private static let phoneFile = "phone.json"

    var phone: PhoneState? { read(PhoneState.self, Self.phoneFile) }

    /// False when it is older than what is already here: messages can arrive out of order.
    @discardableResult
    func save(phone state: PhoneState) -> Bool {
        if let saved = phone, saved.sentAt > state.sentAt { return false }
        return (try? write(state, Self.phoneFile)) != nil
    }

    /// The best reading already on the watch.
    var savedWatchReading: WatchReading { .choose(own: saved.asSaved, phone: phone) }

    /// Ask the Mac. Falls back to the best saved reading.
    func loadWatchReading(from api: NotchAPI?, now: () -> Date = { Date() }) async -> WatchReading {
        let own = await loadUsage(from: api, now: now).readings
        // Read after the request, because the iPhone may have sent something meanwhile.
        return .choose(own: own, phone: phone)
    }

    /// Ask the Mac at the address the iPhone sent.
    func loadWatchReading(timeout: TimeInterval) async -> WatchReading {
        await loadWatchReading(
            from: phone?.address.flatMap(ServerAddress.parse).map { APIClient(baseURL: $0, usageTimeout: timeout) })
    }
}
