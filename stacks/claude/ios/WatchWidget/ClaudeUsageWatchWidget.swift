import SwiftUI
import WidgetKit

/// The Smart Stack widget. Tapping it opens the watch app, which is what watchOS does by itself.
@main
struct ClaudeUsageWatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ClaudeUsageWatch", provider: Provider()) { entry in
            GaugesView(text: WatchText(reading: entry.reading, now: entry.date))
                .containerBackground(Color(white: 0.13), for: .widget)
        }
        .configurationDisplayName("Claude Usage")
        .description("How much is left of the 5-hour, weekly and Fable limits.")
        .supportedFamilies([.accessoryRectangular])
        .contentMarginsDisabled()
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let reading: WatchReading
}

/// watchOS calls this when it wants something to draw.
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, reading: .empty) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) {
        completion(Entry(date: .now, reading: ReadingStore.shared?.savedWatchReading ?? .empty))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) {
        Task {
            let reading = await ReadingStore.shared?.loadWatchReading(timeout: 10) ?? .empty
            let now = Date.now
            var entries = [Entry(date: now, reading: reading)]
            // If watchOS has not refreshed the widget by then, it turns old by itself.
            if let end = reading.currentUntil, end > now { entries.append(Entry(date: end, reading: reading)) }
            // A request, not a promise: watchOS decides.
            completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60))))
        }
    }
}

/// The three dials along a half circle: 5-hour larger at the top, the others lower and leaning out.
struct GaugesView: View {
    let text: WatchText

    /// Laid out for a 46 mm watch and scaled to the others.
    private static let design = CGSize(width: 192, height: 84)

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width / Self.design.width, geo.size.height / Self.design.height)
            // Everything moves up for the time, which is wide enough to reach the outer names.
            let up: CGFloat = text.widgetTime == nil ? 0 : 4
            ZStack {
                gauge(text.week, width: 58, tilt: -16, s).position(x: 35 * s, y: (48 - up) * s)
                gauge(text.fiveHour, width: 70, tilt: 0, s).position(x: 96 * s, y: (39 - up) * s)
                gauge(text.fable, width: 58, tilt: 16, s).position(x: 157 * s, y: (48 - up) * s)
                if let time = text.widgetTime {
                    Text(time).font(.system(size: 10 * s, weight: .medium))
                        .foregroundStyle(text.isCurrent ? Color.white.opacity(0.65) : .orange)
                        .position(x: 96 * s, y: 78 * s)
                }
            }
            .lineLimit(1)
            .frame(width: Self.design.width * s, height: Self.design.height * s)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func gauge(_ dial: WatchText.Dial, width: CGFloat, tilt: Double, _ s: CGFloat) -> some View {
        VStack(spacing: 0) {
            WatchDial(dial: dial, width: width * s).rotationEffect(.degrees(tilt)).widgetAccentable()
            Text(dial.percent ?? "–").font(.system(size: 15 * s, weight: .semibold, design: .rounded))
                .foregroundStyle(dial.color)
                .padding(.top, -4 * s)
            Text(dial.name).font(.system(size: 10 * s, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.65))
                .padding(.top, -3 * s)
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dial.spoken)
    }
}
