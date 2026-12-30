import SwiftUI

struct WatchContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    let model: WatchModel
    /// Drives the needles, which rest at E while this is false.
    @State private var isOpen = false

    var body: some View {
        // Redrawn each minute, so a reading goes old on a screen that stays on.
        TimelineView(.everyMinute) { _ in
            WatchDashboard(
                text: WatchText(reading: model.reading, now: .now), waiting: model.waiting,
                hasAddress: model.hasAddress, isOpen: isOpen)
        }
        .onChange(of: scenePhase, initial: true) { previous, phase in
            if previous == .background {
                isOpen = false
                model.markOld()
            }
            if phase == .active {
                isOpen = true
                Task { await model.refresh() }
            }
        }
    }
}

/// The big 5-hour dial, the weekly and Fable dials below it, and where the numbers came from.
struct WatchDashboard: View {
    let text: WatchText
    let waiting: String?
    let hasAddress: Bool
    let isOpen: Bool

    /// Laid out for a 46 mm watch and scaled to the others.
    private static let design = CGSize(width: 208, height: 248)

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width / Self.design.width, geo.size.height / Self.design.height)
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Text("5-hour").font(.system(size: 14 * s, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.65))
                    // The dial has blank space above its arc and below its hub for the words.
                    WatchDial(dial: text.fiveHour, width: 138 * s, isOpen: isOpen).padding(.top, -6 * s)
                    fiveHourNumber(s).frame(height: 32 * s).padding(.top, -17 * s)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(text.fiveHour.spoken)
                HStack(spacing: 10 * s) {
                    small(text.week, index: 1, s)
                    small(text.fable, index: 2, s)
                }
                .padding(.top, 1 * s)
                footer(s).padding(.top, 1 * s)
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .padding(.top, 17 * s)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        // The clock's row is free on the left and in the middle.
        .ignoresSafeArea()
        .background(.black)
    }

    @ViewBuilder private func fiveHourNumber(_ s: CGFloat) -> some View {
        if let percent = text.fiveHour.percent {
            HStack(alignment: .firstTextBaseline, spacing: 2 * s) {
                Text(percent).font(.system(size: 28 * s, weight: .semibold, design: .rounded))
                    .foregroundStyle(text.isCurrent ? .white : text.fiveHour.color)
                Text("left").font(.system(size: 12 * s, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.6))
            }
        } else {
            Text(text.noFiveHour).font(.system(size: 14 * s, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))
        }
    }

    private func small(_ dial: WatchText.Dial, index: Int, _ s: CGFloat) -> some View {
        VStack(spacing: 0) {
            Text(dial.name).font(.system(size: 11 * s, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.65))
            WatchDial(dial: dial, width: 76 * s, isOpen: isOpen, index: index).padding(.top, -4 * s)
            Text(dial.percent ?? "–").font(.system(size: 15 * s, weight: .semibold, design: .rounded))
                .foregroundStyle(dial.color)
                .padding(.top, -8 * s)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dial.spoken)
    }

    /// When it was read, then the route it came by. Short lines: the corners are round.
    private func footer(_ s: CGFloat) -> some View {
        VStack(spacing: 0) {
            if let time = text.time {
                Text(time).foregroundStyle(text.isCurrent ? Color.white.opacity(0.6) : .orange)
            }
            if let line = waiting ?? text.route ?? (hasAddress ? nil : "Open the iPhone app") {
                Text(line).foregroundStyle(.white.opacity(0.6))
            }
        }
        .font(.system(size: 12 * s, weight: .medium))
        .minimumScaleFactor(0.8)
    }
}
