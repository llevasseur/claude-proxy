import NotchCore
import SwiftUI

/// One equal column per allowance window, and one shared caption for the hovered
/// window's pace read.
struct GaugesSection: View {
    let usage: UsageSnapshot?
    let headline: UsageWindowMeter?
    let isOpen: Bool
    let isStale: Bool

    @State private var hovered: String?

    var body: some View {
        let windows = usage?.windows ?? []
        VStack(alignment: .leading, spacing: 8) {
            if windows.isEmpty {
                Text(usage?.unavailable ?? (usage == nil ? "Waiting for the server's first reading." : "No allowance window measured yet."))
                    .font(Theme.body)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 176, alignment: .center)
            } else {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(Array(windows.enumerated()), id: \.element.id) { index, meter in
                        GaugeColumn(meter: meter, index: index, isOpen: isOpen, isHovered: hovered == meter.kind)
                            .frame(maxWidth: .infinity)
                            .onHover { inside in
                                if inside {
                                    hovered = meter.kind
                                } else if hovered == meter.kind {
                                    hovered = nil
                                }
                            }
                    }
                }
                .opacity(isStale ? 0.45 : 1)

                let focus = windows.first { $0.kind == hovered } ?? headline ?? windows.first
                Text(hovered == nil ? usage?.note ?? focus?.pace.blurb ?? "" : focus?.pace.blurb ?? "")
                    .font(Theme.small)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                    .lineSpacing(2)
                    .frame(maxWidth: .infinity, minHeight: Theme.Panel.captionHeight, alignment: .topLeading)
                    .id(focus?.kind)
                    .transition(.opacity)
                    .animation(.easeOut(duration: 0.14), value: focus?.kind)
            }
        }
    }
}

struct GaugeColumn: View {
    let meter: UsageWindowMeter
    let index: Int
    let isOpen: Bool
    let isHovered: Bool

    var body: some View {
        let tone = Tone(meter.pace.status)
        let foot = MeterText.foot(meter)
        let dry = MeterText.expectedEmpty(meter)
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                // "Weekly window" truncated beside its chip at three columns, and every
                // column here is a window, so the word carries nothing.
                Text(meter.label.replacingOccurrences(of: " window", with: "").uppercased())
                    .font(Theme.label)
                    .tracking(Theme.labelTracking)
                    .foregroundStyle(isHovered ? Theme.text : Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                StatusChip(text: MeterText.status(meter), tone: tone)
            }
            FuelDial(
                left: MeterText.left(meter),
                projectedLeft: MeterText.projectedLeft(meter),
                low: MeterText.isLow(meter),
                tone: tone,
                isOpen: isOpen,
                index: index
            )
            .frame(width: Theme.Panel.dialWidth)
            // The viewBox carries blank sky above the arc; let the label row sit in it.
            .padding(.top, -6)

            // The reading tucks into the dial's open mouth, under the hub.
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(MeterText.remainingDigits(meter))
                    .font(Theme.numerals(28))
                    .foregroundStyle(Theme.text)
                    .contentTransition(.numericText(value: MeterText.remaining(meter)))
                    .animation(.snappy, value: MeterText.remaining(meter))
                Text("% left")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.muted)
            }
            .padding(.top, -14)

            VStack(spacing: 2) {
                Text(foot.text)
                    .foregroundStyle(foot.isCaveat ? Theme.warn.opacity(0.85) : Theme.muted)
                    .help(foot.help ?? "")
                if let dry {
                    Text("runs dry \(MeterText.resetClock(dry))").foregroundStyle(tone.color)
                } else if let source = MeterText.source(meter) {
                    Text(source).foregroundStyle(Theme.faint)
                }
            }
            .font(Theme.small.monospacedDigit())
            .lineLimit(1)
            .padding(.top, 2)
        }
    }
}

struct StatusChip: View {
    let text: String
    let tone: Tone

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tone.color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .frame(height: 18)
            .background(Capsule().fill(tone.color.opacity(0.14)))
    }
}
