import Foundation
import NotchCore

/// The words and numbers each size shows. Kept apart from the views so tests can read them.
/// Percentages are what is left, as in Claude Notch. The Scriptable widget in `stacks/claude/widget`
/// has the same wording for times, but shows percent used.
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

    /// One decimal under ten, and a bare `0%` when nothing is left.
    static func percentLeft(_ window: UsageWindowMeter) -> String {
        let digits = MeterText.remainingDigits(window)
        return digits == "0.0" ? "0%" : "\(digits)%"
    }

    /// `resets in 3h 4m`, or nil when the reset time is unknown or already past.
    func reset(_ window: UsageWindowMeter) -> String? {
        guard let date = window.resetsAt.flatMap(UsageMath.parseDate), date > now else { return nil }
        return "resets in \(Format.duration(ms: date.timeIntervalSince(now) * 1000))"
    }

    // MARK: Lock Screen

    private static func summary(_ window: UsageWindowMeter) -> String {
        "\(shortLabel(window)) \(percentLeft(window))"
    }

    private var todayCost: String { readings.cost(.today).map { Format.usd($0.cost.total) } ?? "–" }

    /// Longest wording first; the view uses the first that fits beside the date iOS adds. The cost
    /// goes first, then the window's name, then "left". The time never does.
    var inline: [String] {
        guard let window = UsageMath.headline(readings.windows) else {
            let age = readings.staleSince.map { " as of \(shortStaleTime($0))" } ?? ""
            return ["Claude\(age) · \(todayCost)"]
        }
        let percent = "\(Self.percentLeft(window)) left"
        let usage = "\(Self.shortLabel(window)) \(percent)"
        guard let since = readings.staleSince else { return ["\(usage) · \(todayCost)", usage, percent] }
        let when = shortStaleTime(since)
        let preposition = parts(since).day == nil ? "at" : "on"
        return [
            "\(usage) as of \(when) · \(todayCost)",
            "\(usage) as of \(when)",
            "\(usage) \(preposition) \(when)",
            "\(percent) \(preposition) \(when)",
            "\(Self.percentLeft(window)) \(preposition) \(when)",
        ]
    }

    /// At most three lines. A saved reading puts both windows on the first, so its time fits.
    var rectangular: [String] {
        let usage = readings.windows.filter { $0.kind == "5h" || $0.kind == "week" }.map(Self.summary)
        guard let since = readings.staleSince else {
            return usage.map { "\($0) left" } + ["Today \(todayCost)"]
        }
        let joined = usage.isEmpty ? [] : [usage.joined(separator: " · ") + " left"]
        return joined + ["Today \(todayCost)", staleLabel(since)]
    }

    struct Circular: Equatable {
        var percent: String
        /// Fraction left for the gauge. Nil with no reading, which draws no needle.
        var left: Double?
        /// Set for a saved reading only; the view then draws a pause mark too.
        var staleTime: String?
    }

    var circular: Circular {
        let window = UsageMath.headline(readings.windows)
        return Circular(
            percent: window.map(Self.percentLeft) ?? "–",
            left: window.map(MeterText.left),
            staleTime: readings.usageStaleSince.map(shortStaleTime))
    }

    // MARK: Control Center

    /// Always the 5-hour window, unlike the Lock Screen sizes that have room for only one.
    struct Control: Equatable, Sendable {
        var title: String
        /// When the number was read, date included. Always set beside a percentage: iOS can leave
        /// a control on screen for days without asking for a new one, so it must age honestly.
        var readAt: String?
        /// Percent left, to the nearest ten. Nil draws no needle, so a saved reading never looks
        /// current.
        var needle: Int?

        /// A symbol in `Dial.xcassets`, which `scripts/make-dial-symbols.mjs` draws.
        var icon: String { needle.map { "dial-\($0)" } ?? "dial-no-needle" }
    }

    static func needleStep(_ window: UsageWindowMeter) -> Int {
        Int((MeterText.left(window) * 10).rounded()) * 10
    }

    var control: Control {
        guard let usage = readings.usage else { return Control(title: "No reading yet") }
        guard let window = readings.windows.first(where: { $0.kind == "5h" }) else {
            return Control(title: "No 5h reading")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        // 24-hour, as in Notch: the control cuts off text as long as "Dec 30, 12:58 PM".
        formatter.dateFormat = "MMM d HH:mm"
        return Control(
            title: "\(Self.shortLabel(window)) \(Self.percentLeft(window)) left",
            readAt: formatter.string(from: usage.at),
            needle: readings.usageFailed ? nil : Self.needleStep(window))
    }
}
