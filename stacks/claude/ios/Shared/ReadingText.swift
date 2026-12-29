import Foundation
import NotchCore

/// The words and numbers each size shows. Kept apart from the views so tests can read them.
/// The wording matches the Scriptable widget in `stacks/claude/widget`.
struct ReadingText {
    let readings: Readings
    let now: Date
    var timeZone: TimeZone = .current

    // MARK: Times

    /// `3:42 PM` on the phone's clock, plus `Dec 11` when `date` is not today.
    private func parts(_ date: Date) -> (time: String, day: String?) {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "h:mm a"
        let time = formatter.string(from: date)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        if calendar.isDate(date, inSameDayAs: now) { return (time, nil) }
        formatter.dateFormat = "MMM d"
        return (time, formatter.string(from: date))
    }

    func staleLabel(_ date: Date) -> String {
        let (time, day) = parts(date)
        return day.map { "as of \($0) \(time)" } ?? "as of \(time)"
    }

    /// The time alone, or the date alone for an older reading, where only one fits.
    func shortStaleTime(_ date: Date) -> String {
        let (time, day) = parts(date)
        return day ?? time
    }

    // MARK: Small, medium and the app

    /// Nil when there is no reading at all, so no time is shown for numbers that are not there.
    var footer: String? {
        if readings.isEmpty { return nil }
        if let since = readings.staleSince { return staleLabel(since) }
        return "updated \(parts(now).time)"
    }

    /// Why there are no gauges to draw.
    var noGauges: String {
        guard let usage = readings.usage else { return "No reading yet" }
        return usage.value.unavailable ?? "No usage windows"
    }

    static func shortLabel(_ window: UsageWindowMeter) -> String {
        switch window.kind {
        case "5h": "5h"
        case "week": "Week"
        case "weekFable": "Fable"
        default: window.label
        }
    }

    /// `resets in 3h 4m`, or nil when the reset time is unknown or already past.
    func reset(_ window: UsageWindowMeter) -> String? {
        guard let date = window.resetsAt.flatMap(UsageMath.parseDate), date > now else { return nil }
        return "resets in \(Format.duration(ms: date.timeIntervalSince(now) * 1000))"
    }

    // MARK: Lock Screen

    private static func summary(_ window: UsageWindowMeter) -> String {
        "\(shortLabel(window)) \(Format.percent(window.utilization))"
    }

    private var todayCost: String { readings.cost(.today).map { Format.usd($0.cost.total) } ?? "–" }

    /// One line, longest wording first; the view uses the first that fits. iOS puts the date in
    /// front and cuts what is too long, so without the shorter ones a saved reading's time was
    /// cut to `11:40 A…`. The cost is dropped first and the time never is.
    var inline: [String] {
        guard let window = UsageMath.headline(readings.windows) else {
            let age = readings.staleSince.map { " as of \(shortStaleTime($0))" } ?? ""
            return ["Claude\(age) · \(todayCost)"]
        }
        let usage = Self.summary(window)
        guard let since = readings.staleSince else { return ["\(usage) · \(todayCost)", usage] }
        let when = shortStaleTime(since)
        let preposition = parts(since).day == nil ? "at" : "on"
        return [
            "\(usage) as of \(when) · \(todayCost)",
            "\(usage) as of \(when)",
            "\(usage) \(preposition) \(when)",
            "\(Format.percent(window.utilization)) \(preposition) \(when)",
        ]
    }

    /// At most three lines. A saved reading puts both windows on the first, so its time fits.
    var rectangular: [String] {
        let usage = readings.windows.filter { $0.kind == "5h" || $0.kind == "week" }.map(Self.summary)
        guard let since = readings.staleSince else { return usage + ["Today \(todayCost)"] }
        let joined = usage.isEmpty ? [] : [usage.joined(separator: " · ")]
        return joined + ["Today \(todayCost)", staleLabel(since)]
    }

    struct Circular: Equatable {
        var percent: String
        var fraction: Double
        /// Set for a saved reading only; the view then draws a pause mark too.
        var staleTime: String?
    }

    var circular: Circular {
        let window = UsageMath.headline(readings.windows)
        return Circular(
            percent: window.map { Format.percent($0.utilization) } ?? "–",
            fraction: min(max(window?.utilization ?? 0, 0), 1),
            staleTime: readings.usageStaleSince.map(shortStaleTime))
    }
}
