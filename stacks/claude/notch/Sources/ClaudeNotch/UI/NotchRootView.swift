import NotchCore
import SwiftUI

/// What the panel draws, read once from one provider's store so everything below takes values.
struct PanelData {
    var provider: UsageProvider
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

    /// When the numbers were measured, for a provider whose readings can be old while its
    /// server is live. Claude's are polled every minute, so only GPT has one.
    var readingAt: Date? {
        provider == .gpt ? usage?.observedAt.flatMap(UsageMath.parseDate) : nil
    }

    @MainActor
    static func read(_ store: NotchStore, provider: UsageProvider, fixtures: Bool) -> PanelData {
        // `--preview` falls back to the UI's own fixture while the store has nothing.
        if fixtures, store.usage == nil {
            let usage = PreviewFixtures.usage()
            return PanelData(
                provider: provider, usage: usage, headline: MeterText.headline(usage.windows), freshness: .live,
                updatedAt: Date(), cost: PreviewFixtures.cost(for: store.costRange),
                costIsLoading: false, costError: nil
            )
        }
        return PanelData(
            provider: provider,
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

/// The one meter the idle notch shows, and whose it is.
struct CollapsedHeadline {
    var provider: UsageProvider
    var meter: UsageWindowMeter
    var isStale: Bool

    /// The window closest to trouble across providers. A provider whose server is down only
    /// speaks when no other has a current reading.
    static func pick(_ panels: [PanelData]) -> CollapsedHeadline? {
        let all = panels.compactMap { panel in
            panel.headline.map { CollapsedHeadline(provider: panel.provider, meter: $0, isStale: panel.isStale) }
        }
        let current = all.filter { !$0.isStale }
        return (current.isEmpty ? all : current).reduce(nil) { best, next in
            guard let best else { return next }
            return UsageMath.isWorse(next.meter, than: best.meter) ? next : best
        }
    }
}

struct NotchRootView: View {
    @ObservedObject var controller: NotchController
    @ObservedObject var claude: NotchStore
    @ObservedObject var gpt: NotchStore
    let supervisor: ServiceSupervisor?
    let usesFixtures: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let panels = [
            PanelData.read(claude, provider: .claude, fixtures: usesFixtures),
            PanelData.read(gpt, provider: .gpt, fixtures: usesFixtures),
        ]
        let data = panels.first { $0.provider == controller.provider } ?? panels[0]
        let headline = CollapsedHeadline.pick(panels)
        let g = controller.geometry
        let open = controller.isExpanded
        let ears = headline != nil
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
                CollapsedEars(geometry: g, headline: headline)
                    .opacity(open ? 0 : 1)
                    .animation(open ? .easeOut(duration: 0.08) : Theme.Motion.contentIn, value: open)

                ExpandedContent(
                    data: data, panels: panels, provider: $controller.provider, geometry: g, isOpen: open,
                    isPinned: controller.isPinned, costRange: costRange, supervisor: supervisor, usesFixtures: usesFixtures,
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

    /// One range for both tabs, so switching compares like with like.
    private var costRange: Binding<CostRange> {
        Binding(
            get: { claude.costRange },
            set: { range in
                claude.costRange = range
                gpt.costRange = range
            }
        )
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

/// The idle state: a tiny gauge and the provider's initial in the left ear, "% left" in the
/// right, nothing moving.
struct CollapsedEars: View {
    let geometry: NotchGeometry
    let headline: CollapsedHeadline?

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if let headline {
                    HStack(spacing: 3) {
                        MiniGauge(left: MeterText.left(headline.meter), color: color(headline.meter))
                            .frame(width: Theme.Collapsed.miniGauge, height: Theme.Collapsed.miniGauge * 0.68)
                        Text(headline.provider.title.prefix(1))
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
            .frame(width: Theme.Collapsed.ear)

            Color.clear.frame(width: geometry.notchWidth)

            Group {
                if let headline {
                    Text("\(MeterText.remainingDigits(headline.meter))%")
                        .font(Theme.numerals(Theme.Collapsed.readout))
                        .foregroundStyle(color(headline.meter))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .frame(width: Theme.Collapsed.ear)
        }
        .frame(height: geometry.notchHeight)
        .opacity(headline?.isStale == true ? 0.35 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(headline.map { "\($0.provider.title) \($0.meter.label): \(MeterText.remainingDigits($0.meter))% left" } ?? "")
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
    let panels: [PanelData]
    @Binding var provider: UsageProvider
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
                freshness: data.freshness, updatedAt: data.updatedAt, readingAt: data.readingAt,
                hasReading: data.usage != nil,
                notchWidth: geometry.notchWidth, isOpen: isOpen, isPinned: isPinned,
                supervisor: supervisor, onPin: onPin
            )
            .frame(height: geometry.notchHeight)

            ProviderTabs(panels: panels, selection: $provider)
                .padding(.top, 4)

            GaugesSection(usage: data.usage, headline: data.headline, isOpen: isOpen, isStale: data.isStale)
                .padding(.top, 10)
                // A new identity per provider, so a needle never sweeps from one's reading to the other's.
                .id(data.provider)

            Rectangle().fill(Theme.hairline).frame(height: 1)
                .padding(.top, 6)
                .padding(.bottom, 12)

            CostSection(cost: data.cost, isLoading: data.costIsLoading, error: data.costError, range: $costRange)

            Group {
                if let supervisor {
                    LiveServicesFooter(supervisor: supervisor, provider: data.provider)
                } else {
                    ServicesFooter(
                        proxy: usesFixtures ? .running(adopted: false) : .unknown,
                        server: usesFixtures ? .running(adopted: true) : .unknown,
                        proxyPort: data.provider == .gpt ? 8026 : 8787,
                        serverPort: data.provider == .gpt ? 4319 : 8788,
                        openDashboard: data.provider == .gpt ? nil : {}
                    )
                }
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, Theme.Panel.padding)
        .padding(.bottom, 14)
    }
}
