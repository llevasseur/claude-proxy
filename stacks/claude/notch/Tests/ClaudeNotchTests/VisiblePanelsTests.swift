import NotchCore
import Testing
@testable import ClaudeNotch

struct VisiblePanelsTests {
    private func panel(_ provider: UsageProvider, used: Double) -> PanelData {
        let meter = UsageWindowMeter(
            kind: "week", label: "Weekly window", utilization: used, resetsAt: nil,
            source: "live", learned: nil, usedUnits: nil, limitUnits: nil, coverage: 1,
            pace: UsagePace(status: .onPace, elapsed: 0.5, projected: used, exhaustsInMs: nil, blurb: ""))
        return PanelData(
            provider: provider, usage: nil, headline: meter, freshness: .live, updatedAt: nil,
            cost: nil, costIsLoading: false, costError: nil)
    }

    /// GPT is the closest to its limit, so it holds the closed notch whenever it is visible.
    private var all: [PanelData] { [panel(.claude, used: 0.2), panel(.gpt, used: 0.8)] }

    @Test func switchedOffProviderLeavesTheTabsAndTheClosedNotch() {
        let visible = VisiblePanels(all, switchedOff: [.gpt], selection: .gpt)
        #expect(visible.panels.map(\.provider) == [.claude])
        #expect(visible.selected?.provider == .claude)
        #expect(visible.headline?.provider == .claude)
    }

    @Test func switchingBackOnRestoresTheTabAndTheSelection() {
        let visible = VisiblePanels(all, switchedOff: [], selection: .gpt)
        #expect(visible.panels.map(\.provider) == [.claude, .gpt])
        #expect(visible.selected?.provider == .gpt)
        #expect(visible.headline?.provider == .gpt)
    }

    @Test func nothingIsShownWithEveryProxyOff() {
        let visible = VisiblePanels(all, switchedOff: [.claude, .gpt], selection: .claude)
        #expect(visible.panels.isEmpty)
        #expect(visible.selected == nil)
        #expect(visible.headline == nil)
    }
}
