import NotchCore
import SwiftUI
import WidgetKit

extension PaceStatus {
    var color: Color {
        switch self {
        case .safe: .green
        case .onPace: .yellow
        case .aggressive: .orange
        case .exhausted: .red
        }
    }
}

/// One allowance window: its name, percentage, bar and time to reset.
struct GaugeRow: View {
    let window: UsageWindowMeter
    let text: ReadingText

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(ReadingText.shortLabel(window)).fontWeight(.semibold)
                Spacer()
                Text(Format.percent(window.utilization))
                    .fontWeight(.bold).monospacedDigit()
                    .foregroundStyle(window.pace.status.color)
            }
            .font(.system(size: 12))
            Capsule().fill(.quaternary)
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { space in
                        let fraction = min(max(window.utilization, 0), 1)
                        Capsule().fill(window.pace.status.color)
                            .frame(width: fraction > 0 ? max(space.size.width * fraction, 6) : 0)
                    }
                }
                .widgetAccentable()
            if let reset = text.reset(window) {
                Text(reset).font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// `Today` or `7 days`, with the request count where there is room for it.
struct CostColumn: View {
    let label: String
    let summary: CostSummary
    var showRequests = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            Text(Format.usd(summary.cost.total)).font(.system(size: 16, weight: .bold))
            if showRequests {
                Text("\(Format.count(summary.requests)) req").font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        // Shrink only for a long number, never because the column is short of height.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// When the numbers were read. Orange for a saved reading, and the words change too.
struct ReadingFooter: View {
    let text: ReadingText

    var body: some View {
        if let footer = text.footer {
            Text(footer)
                .font(.system(size: 9))
                .foregroundStyle(text.readings.staleSince == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                .lineLimit(1)
        }
    }
}
