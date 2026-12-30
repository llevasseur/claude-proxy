import NotchCore
import SwiftUI
import WidgetKit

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
        VStack(alignment: .leading, spacing: 4) {
            if windows.isEmpty { NoGauges(text: text) }
            HStack(alignment: .top, spacing: 8) {
                ForEach(windows) { DialColumn(window: $0, text: text, numberSize: 18) }
            }
            Spacer(minLength: 0)
            if let today = text.readings.cost(.today), let week = text.readings.cost(.last(days: 7)) {
                HStack {
                    CostColumn(label: "Today", summary: today)
                    Spacer()
                    CostColumn(label: "7 days", summary: week)
                }
            }
            ReadingFooter(text: text)
        }
    }
}

struct MediumView: View {
    let text: ReadingText

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 16) {
                if text.readings.windows.isEmpty { NoGauges(text: text) }
                ForEach(text.readings.windows) { DialColumn(window: $0, text: text, numberSize: 20) }
            }
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if let today = text.readings.cost(.today), let week = text.readings.cost(.last(days: 7)) {
                    CostLine(label: "Today", summary: today)
                    Spacer(minLength: 0)
                    CostLine(label: "7 days", summary: week)
                } else {
                    Text("No cost yet").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            ReadingFooter(text: text)
        }
    }
}

/// Label, cost and request count on one line.
private struct CostLine: View {
    let label: String
    let summary: CostSummary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            Text(Format.usd(summary.cost.total)).font(.system(size: 15, weight: .bold))
            Text("\(Format.count(summary.requests)) req").font(.system(size: 9)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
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

/// Notch's smallest gauge for the window closest to its limit. A saved reading adds a pause mark
/// and its time: shapes and words, because iOS draws this in one tint.
struct CircularView: View {
    let circular: ReadingText.Circular

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                MiniGauge(left: circular.left, color: .primary, track: .primary.opacity(0.3))
                    .frame(width: 44, height: 25)
                    .widgetAccentable()
                    .accessibilityHidden(true)
                HStack(spacing: 2) {
                    if circular.staleTime != nil {
                        Image(systemName: "pause.fill").font(.system(size: 8)).accessibilityLabel("Saved reading")
                    }
                    Text(circular.percent).font(.system(size: 15, weight: .bold))
                        .accessibilityLabel(circular.left == nil ? "No reading yet" : "\(circular.percent) left")
                }
                if let time = circular.staleTime {
                    Text(time).font(.system(size: 8, weight: .bold))
                } else if circular.left != nil {
                    Text("left").font(.system(size: 9, weight: .medium)).accessibilityHidden(true)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(.horizontal, 8)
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
