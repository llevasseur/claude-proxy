import NotchCore
import SwiftUI

/// Claude and GPT side by side, minus any whose proxy is off. Each tab carries its own tightest
/// window, so the one not selected still says how much is left.
struct ProviderTabs: View {
    let panels: [PanelData]
    @Binding var selection: UsageProvider
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(panels, id: \.provider) { panel in
                let selected = panel.provider == selection
                Button {
                    // This tab may be standing in for a hidden one, which stays the remembered choice.
                    guard !selected else { return }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { selection = panel.provider }
                } label: {
                    HStack(spacing: 6) {
                        Text(panel.provider.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(selected ? Theme.text : Theme.muted)
                        if let headline = panel.headline {
                            Text("\(MeterText.remainingDigits(headline))%")
                                .font(Theme.numerals(11))
                                .foregroundStyle(Tone(headline.pace.status).color)
                                .opacity(panel.isStale ? 0.4 : 1)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .background {
                        if selected {
                            Capsule().fill(Color.white.opacity(0.14)).matchedGeometryEffect(id: "provider", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label(panel))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(Theme.well))
    }

    private func label(_ panel: PanelData) -> String {
        guard let headline = panel.headline else { return panel.provider.title }
        return "\(panel.provider.title), \(headline.label), \(MeterText.remainingDigits(headline))% left"
    }
}
