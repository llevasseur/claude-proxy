import SwiftUI
import WidgetKit

@main
struct ClaudeUsageBundle: WidgetBundle {
    var body: some Widget {
        ClaudeUsageWidget()
        if #available(iOS 18, *) { ClaudeUsageControl() }
    }
}

struct ClaudeUsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ClaudeUsage", provider: Provider()) { entry in
            WidgetView(text: ReadingText(readings: entry.readings, now: entry.date))
        }
        .configurationDisplayName("Claude Usage")
        .description("Usage gauges, and today's and the last seven days' cost.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
        .contentMarginsDisabled()
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let readings: Readings
}

/// iOS calls this when it wants something to draw.
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, readings: .empty) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) {
        Task { completion(await Self.entry()) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) {
        Task {
            let entry = await Self.entry()
            // Nothing else refreshes the control on a schedule.
            if #available(iOS 18, *) { ControlCenter.shared.reloadAllControls() }
            // A request, not a promise: iOS decides, and usually takes 15 to 60 minutes.
            completion(Timeline(entries: [entry], policy: .after(entry.date.addingTimeInterval(15 * 60))))
        }
    }

    private static func entry() async -> Entry {
        let readings = await ReadingStore.shared?.load().readings ?? .empty
        return Entry(date: .now, readings: readings)
    }
}
