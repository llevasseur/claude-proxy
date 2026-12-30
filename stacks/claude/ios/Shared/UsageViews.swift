import NotchCore
import SwiftUI
import WidgetKit

extension Color {
    fileprivate init(light: UInt32, dark: Color) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(Color(hex: light)) })
    }
}

extension PaceStatus {
    /// Claude Notch's pace colours, and darker ones that stay readable on a light background.
    var color: Color {
        let tone = Tone(self)
        return switch tone {
        case .good: Color(light: 0x1C8748, dark: tone.color)
        case .signal: Color(light: 0x0E7C6C, dark: tone.color)
        case .warn: Color(light: 0xA85F00, dark: tone.color)
        case .bad: Color(light: 0xC92A48, dark: tone.color)
        }
    }
}

extension DialColors {
    /// Notch's dial on a light or a dark background.
    static let phone = DialColors(
        needle: .primary, hub: Color(uiColor: .systemGray5), track: .primary.opacity(0.14), marks: .secondary,
        low: PaceStatus.exhausted.color)
}

/// The percentage large, then "left".
struct PercentLeft: View {
    let window: UsageWindowMeter
    let size: CGFloat
    var color: Color = .primary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(ReadingText.percentLeft(window))
                .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(color)
            Text("left").font(.system(size: max(size * 0.45, 9), weight: .medium)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        // Shrinks beside a second dial, so a wide `100%` does not take that one's room.
        .minimumScaleFactor(0.7)
    }
}

/// One allowance window in a widget: its name, a still dial, percent left and time to reset.
struct DialColumn: View {
    let window: UsageWindowMeter
    let text: ReadingText
    let numberSize: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            Text(ReadingText.shortLabel(window)).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            DialFace(
                left: MeterText.left(window), projectedLeft: MeterText.projectedLeft(window), low: MeterText.isLow(window),
                tone: window.pace.status.color, colors: .phone, marksScale: 1.6
            )
            .widgetAccentable()
            .accessibilityHidden(true)
            // The dial has blank space at its sides, above its arc and below its hub, so it may
            // reach past the column and the words may sit in it.
            .padding(.horizontal, -7)
            .padding(.top, -4)
            PercentLeft(window: window, size: numberSize, color: window.pace.status.color)
                .padding(.top, -numberSize * 0.4)
            if let reset = text.reset(window) {
                Text(reset).font(.system(size: 9)).foregroundStyle(.secondary).minimumScaleFactor(0.7)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// One allowance window in the app: Notch's dial with its needle sweep, and the pace in words.
struct DialRow: View {
    let window: UsageWindowMeter
    let text: ReadingText
    let isOpen: Bool
    let index: Int

    var body: some View {
        let color = window.pace.status.color
        HStack(spacing: 16) {
            VStack(spacing: 0) {
                FuelDial(
                    left: MeterText.left(window), projectedLeft: MeterText.projectedLeft(window),
                    low: MeterText.isLow(window), tone: color, colors: .phone, isOpen: isOpen, index: index,
                    parkDelay: 0
                )
                .accessibilityHidden(true)
                PercentLeft(window: window, size: 26).padding(.top, -14)
            }
            .frame(width: 150)
            VStack(alignment: .leading, spacing: 6) {
                Text(window.label).font(.headline)
                Text(MeterText.status(window))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(color)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(color.opacity(0.14)))
                if let reset = text.reset(window) {
                    Text(reset).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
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
