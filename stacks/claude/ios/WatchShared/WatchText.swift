import Foundation
import NotchCore

/// The words and dials the watch shows. Kept apart from the views so tests can read them.
struct WatchText {
    let reading: WatchReading
    let now: Date
    var timeZone: TimeZone = .current

    struct Dial: Equatable, Identifiable {
        var kind: String
        var name: String
        /// Percent left. Nil when there is no reading of this window.
        var percent: String?
        /// Set only while the reading is current: without it there is no needle and no color.
        var meter: UsageWindowMeter?
        var id: String { kind }
    }

    /// Only ever the window asked for. A missing one gets no number, never another window's.
    private func dial(_ kind: String, _ name: String) -> Dial {
        guard let window = reading.usage?.value.windows.first(where: { $0.kind == kind }) else {
            return Dial(kind: kind, name: name)
        }
        return Dial(
            kind: kind, name: name, percent: ReadingText.percentLeft(window), meter: isCurrent ? window : nil)
    }

    var fiveHour: Dial { dial("5h", "5h") }
    var week: Dial { dial("week", "Week") }
    var fable: Dial { dial("weekFable", "Fable") }

    var isCurrent: Bool { reading.isCurrent(at: now) }

    /// `as of 3:42 PM`, with the date when that was another day. Nil with nothing saved.
    var time: String? {
        reading.usage.map { ReadingText(readings: .empty, now: now, timeZone: timeZone).staleLabel($0.at) }
    }

    /// The widget says when it was read only where that matters: an old reading, or the iPhone's.
    var widgetTime: String? { isCurrent && reading.route == .direct ? nil : time }

    /// How the reading got to the watch. Nil with nothing saved.
    var route: String? {
        switch reading.route {
        case .direct: "Direct from your Mac"
        case .phone: "Sent by your iPhone"
        case .savedDirect: "Saved, from your Mac"
        case nil: nil
        }
    }

    /// Said in place of a 5-hour percentage when there is none.
    var noFiveHour: String { reading.usage == nil ? "No reading yet" : "No 5h reading" }
}
