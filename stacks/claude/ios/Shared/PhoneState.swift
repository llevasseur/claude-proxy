import Foundation
import NotchCore

/// What the iPhone sends to the watch: the server's address, so the watch can ask for itself, and
/// the iPhone's newest usage reading for when it cannot. Costs stay on the phone.
struct PhoneState: Codable, Equatable, Sendable {
    var address: String?
    var usage: Saved<UsageSnapshot>?
    /// The iPhone's last request failed, so `usage` is one it had saved.
    var usageFailed: Bool
    var sentAt: Date

    init(address: String?, readings: Readings, sentAt: Date) {
        self.address = address
        usage = readings.usage
        usageFailed = readings.usageFailed
        self.sentAt = sentAt
    }

    /// WatchConnectivity carries dictionaries of simple values, so this travels as JSON in one.
    private static let key = "phoneState"

    init?(message: [String: Any]) {
        guard let data = message[Self.key] as? Data,
            let state = try? JSONDecoder().decode(PhoneState.self, from: data)
        else { return nil }
        self = state
    }

    var message: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return [Self.key: data]
    }

    /// The watch's message asking the iPhone to read the server now.
    static let request: [String: Any] = ["request": "usage"]

    static func isRequest(_ message: [String: Any]) -> Bool { message["request"] as? String == "usage" }
}
