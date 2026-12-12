import NotchCore
import SwiftUI

/// What the panel draws, read once from the store so everything below takes values.
struct PanelData {
    var usage: UsageSnapshot?
    var headline: UsageWindowMeter?
    var freshness: Freshness
    var updatedAt: Date?
    var cost: CostSummary?
    var costIsLoading: Bool
    var costError: String?

    var isStale: Bool {
        if case .offline = freshness { return true }
        return false
    }

    @MainActor
    static func read(_ store: NotchStore, fixtures: Bool) -> PanelData {
        // `--preview` falls back to the UI's own fixture while the store has nothing.
        if fixtures, store.usage == nil {
            let usage = PreviewFixtures.usage()
            return PanelData(
                usage: usage, headline: MeterText.headline(usage.windows), freshness: .live,
                updatedAt: Date(), cost: PreviewFixtures.cost(for: store.costRange),
                costIsLoading: false, costError: nil
            )
        }
        return PanelData(
            usage: store.usage,
            headline: store.headlineMeter ?? store.usage.flatMap { MeterText.headline($0.windows) },
            freshness: store.freshness,
            updatedAt: store.usageUpdatedAt,
            cost: store.cost,
            costIsLoading: store.costIsLoading,
            costError: store.costError
        )
    }
}

struct NotchRootView: View {
    @ObservedObject var controller: NotchController
    @ObservedObject var store: NotchStore
    let supervisor: ServiceSupervisor?
    let usesFixtures: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let data = PanelData.read(store, fixtures: usesFixtures)
        let g = controller.geometry
        let open = controller.isExpanded
        let ears = data.headline != nil
        let bodyWidth = open ? Theme.Panel.width : g.notchWidth + (ears ? 2 * Theme.Collapsed.ear : 0)
        let shoulder = open ? Theme.Panel.shoulder : Theme.Collapsed.shoulder
        let radius = open ? Theme.Panel.bottomRadius : Theme.Collapsed.bottomRadius
        let height = open ? controller.contentHeight : g.notchHeight
        let shape = NotchShape(shoulder: shoulder, bottomRadius: radius)

        ZStack(alignment: .top) {
            shape
                .fill(Theme.black)
                .shadow(color: .black.opacity(open ? 0.55 : 0), radius: 24, y: 12)

            ZStack(alignment: .top) {
                CollapsedEars(geometry: g, headline: data.headline, isStale: data.isStale)
                    .opacity(open ? 0 : 1)
                    .animation(open ? .easeOut(duration: 0.08) : Theme.Motion.contentIn, value: open)

                ExpandedContent(
                    data: data, geometry: g, isOpen: open, isPinned: controller.isPinned,
                    costRange: $store.costRange, supervisor: supervisor, usesFixtures: usesFixtures,
                    onPin: { [weak controller] in controller?.pin(!(controller?.isPinned ?? false)) }
                )
                .frame(width: Theme.Panel.width)
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { Color.clear.preference(key: ContentHeightKey.self, value: $0.size.height) })
                .opacity(open ? 1 : 0)
                .scaleEffect(open || reduceMotion ? 1 : 0.96, anchor: .top)
                .animation(contentAnimation(open), value: open)
                .allowsHitTesting(open)
                .accessibilityHidden(!open)
            }
            .frame(width: bodyWidth + 2 * shoulder, height: height, alignment: .top)
            .clipShape(shape)
        }
        .frame(width: bodyWidth + 2 * shoulder, height: height)
        .animation(shapeAnimation(open), value: open)
        .animation(shapeAnimation(true), value: controller.contentHeight)
        .animation(shapeAnimation(false), value: ears)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onPreferenceChange(ContentHeightKey.self) { h in
            let clamped = min(Theme.Panel.maxHeight, max(g.notchHeight + 120, h.rounded(.up)))
            if abs(clamped - controller.contentHeight) > 0.5 { controller.contentHeight = clamped }
        }
        .onChange(of: ears, initial: true) { _, visible in controller.earsVisible = visible }
        .environment(\.panelHold, PanelHold { [weak controller] in controller?.setTransientOpen($0) })
        .environment(\.colorScheme, .dark)
    }

    private func shapeAnimation(_ opening: Bool) -> Animation {
        if reduceMotion { return Theme.Motion.reduced }
        return opening ? Theme.Motion.expand : Theme.Motion.collapse
    }

    private func contentAnimation(_ opening: Bool) -> Animation {
        if reduceMotion { return Theme.Motion.reduced }
        return opening ? Theme.Motion.contentIn : Theme.Motion.contentOut
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// The idle state: a tiny gauge in the left ear, "% left" in the right, nothing moving.
struct CollapsedEars: View {
    let geometry: NotchGeometry
    let headline: UsageWindowMeter?
    let isStale: Bool

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if let headline {
                    MiniGauge(left: MeterText.left(headline), color: color(headline))
                }
            }
            .frame(width: Theme.Collapsed.ear)

            Color.clear.frame(width: geometry.notchWidth)

            Group {
                if let headline {
                    Text("\(MeterText.remainingDigits(headline))%")
                        .font(Theme.numerals(Theme.Collapsed.readout))
                        .foregroundStyle(color(headline))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .frame(width: Theme.Collapsed.ear)
        }
        .frame(height: geometry.notchHeight)
        .opacity(isStale ? 0.35 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headline.map { "\($0.label): \(MeterText.remainingDigits($0))% left" } ?? "")
    }

    private func color(_ w: UsageWindowMeter) -> Color {
        if w.pace.status == .exhausted || MeterText.remaining(w) < MeterText.lowFuelPct { return Theme.bad }
        if w.pace.status == .aggressive { return Theme.warn }
        return Theme.idle
    }
}

/// Everything under the shape when it is open, top to bottom.
struct ExpandedContent: View {
    let data: PanelData
    let geometry: NotchGeometry
    let isOpen: Bool
    let isPinned: Bool
    @Binding var costRange: CostRange
    let supervisor: ServiceSupervisor?
    let usesFixtures: Bool
    let onPin: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TopRow(
                freshness: data.freshness, updatedAt: data.updatedAt, hasReading: data.usage != nil,
                notchWidth: geometry.notchWidth, isOpen: isOpen, isPinned: isPinned,
                supervisor: supervisor, onPin: onPin
            )
            .frame(height: geometry.notchHeight)

            GaugesSection(usage: data.usage, headline: data.headline, isOpen: isOpen, isStale: data.isStale)
                .padding(.top, 4)

            Rectangle().fill(Theme.hairline).frame(height: 1)
                .padding(.top, 6)
                .padding(.bottom, 12)

            CostSection(cost: data.cost, isLoading: data.costIsLoading, error: data.costError, range: $costRange)

            Group {
                if let supervisor {
                    LiveServicesFooter(supervisor: supervisor)
                } else {
                    ServicesFooter(
                        proxy: usesFixtures ? .running(adopted: false) : .unknown,
                        server: usesFixtures ? .running(adopted: true) : .unknown,
                        proxyPort: 8787, serverPort: 8788, openDashboard: {}
                    )
                }
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, Theme.Panel.padding)
        .padding(.bottom, 14)
    }
}
