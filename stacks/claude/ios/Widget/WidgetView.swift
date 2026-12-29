import NotchCore
import SwiftUI
import WidgetKit

/// Picks the layout for the size iOS asks for.
struct WidgetView: View {
    @Environment(\.widgetFamily) private var family
    let text: ReadingText

    var body: some View {
        switch family {
        case .accessoryInline:
            ViewThatFits {
                ForEach(text.inline, id: \.self) { Text($0) }
            }
            .containerBackground(.clear, for: .widget)
        case .accessoryCircular:
            CircularView(circular: text.circular).containerBackground(.clear, for: .widget)
        case .accessoryRectangular:
            RectangularView(lines: text.rectangular).containerBackground(.clear, for: .widget)
        case .systemSmall:
            SmallView(text: text).homeScreenStyle()
        default:
            MediumView(text: text).homeScreenStyle()
        }
    }
}

extension View {
    fileprivate func homeScreenStyle() -> some View {
        padding(EdgeInsets(top: 12, leading: 14, bottom: 10, trailing: 14))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(.background, for: .widget)
    }
}

private struct NoGauges: View {
    let text: ReadingText
    var body: some View { Text(text.noGauges).font(.system(size: 11)).foregroundStyle(.secondary) }
}

struct SmallView: View {
    let text: ReadingText

    var body: some View {
        let windows = text.readings.windows.filter { $0.kind == "5h" || $0.kind == "week" }
        VStack(alignment: .leading, spacing: 6) {
            if windows.isEmpty { NoGauges(text: text) }
            ForEach(windows) { GaugeRow(window: $0, text: text) }
            if let today = text.readings.cost(.today), let week = text.readings.cost(.last(days: 7)) {
                HStack {
                    CostColumn(label: "Today", summary: today)
                    Spacer()
                    CostColumn(label: "7 days", summary: week)
                }
            }
            Spacer(minLength: 0)
            ReadingFooter(text: text)
        }
    }
}

struct MediumView: View {
    let text: ReadingText

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    if text.readings.windows.isEmpty { NoGauges(text: text) }
                    ForEach(text.readings.windows) { GaugeRow(window: $0, text: text) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 8) {
                    if let today = text.readings.cost(.today), let week = text.readings.cost(.last(days: 7)) {
                        CostColumn(label: "Today", summary: today, showRequests: true)
                        CostColumn(label: "7 days", summary: week, showRequests: true)
                    } else {
                        Text("No cost yet").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 90, alignment: .leading)
            }
            Spacer(minLength: 0)
            ReadingFooter(text: text)
        }
    }
}

struct RectangularView: View {
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(line).font(.system(size: 14, weight: index == 0 ? .semibold : .regular))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// A ring for the window closest to its limit. A saved reading adds a pause mark above the
/// percentage and its time below: shapes and words, because iOS draws this in one tint.
struct CircularView: View {
    let circular: ReadingText.Circular

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Circle().stroke(.primary.opacity(0.3), lineWidth: 4).padding(2)
            Circle().trim(from: 0, to: circular.fraction)
                .stroke(.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(2)
                .widgetAccentable()
            if let time = circular.staleTime {
                // The time is the widest line, so it sits near the middle, where the ring is widest.
                VStack(spacing: -1) {
                    Image(systemName: "pause.fill").font(.system(size: 8)).accessibilityLabel("Saved reading")
                    Text(circular.percent).font(.system(size: 14, weight: .bold))
                    Text(time).font(.system(size: 8, weight: .bold))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 10)
                .offset(y: -2)
            } else {
                Text(circular.percent)
                    .font(.system(size: 15, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 10)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
    #Preview("Small", as: .systemSmall) {
        ClaudeUsageWidget()
    } timeline: {
        Entry(date: SampleReadings.date, readings: SampleReadings.fresh)
        Entry(date: SampleReadings.date, readings: SampleReadings.offline)
        Entry(date: SampleReadings.date, readings: .empty)
    }

    #Preview("Medium", as: .systemMedium) {
        ClaudeUsageWidget()
    } timeline: {
        Entry(date: SampleReadings.date, readings: SampleReadings.fresh)
        Entry(date: SampleReadings.date, readings: SampleReadings.offline)
        Entry(date: SampleReadings.date, readings: .empty)
    }

    #Preview("Circular", as: .accessoryCircular) {
        ClaudeUsageWidget()
    } timeline: {
        Entry(date: SampleReadings.date, readings: SampleReadings.fresh)
        Entry(date: SampleReadings.date, readings: SampleReadings.offline)
        Entry(date: SampleReadings.date, readings: .empty)
    }
#endif
