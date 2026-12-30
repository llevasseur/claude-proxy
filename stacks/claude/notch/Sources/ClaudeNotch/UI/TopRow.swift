import AppKit
import NotchCore
import SwiftUI

/// The row at notch height: freshness on the left, pin and gear on the right, and the
/// physical notch's strip between them left empty.
struct TopRow: View {
    /// Nil when every proxy is switched off, which leaves only the pin and the gear.
    let data: PanelData?
    let notchWidth: CGFloat
    let isOpen: Bool
    let isPinned: Bool
    let supervisor: ServiceSupervisor?
    let onPin: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Group {
                if let data {
                    if isOpen {
                        TimelineView(.periodic(from: .now, by: 15)) { ctx in label(data, now: ctx.date) }
                    } else {
                        label(data, now: Date())
                    }
                } else {
                    Color.clear
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear.frame(width: notchWidth + 2 * Theme.Panel.notchClearance)

            HStack(spacing: 4) {
                Button(action: onPin) {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 11, weight: .semibold))
                        .rotationEffect(.degrees(45))
                        .foregroundStyle(isPinned ? Theme.text : Theme.muted)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(isPinned ? "Unpin" : "Keep open")

                GearMenu(supervisor: supervisor)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func label(_ data: PanelData, now: Date) -> some View {
        FreshnessLabel(
            freshness: data.freshness, updatedAt: data.updatedAt, readingAt: data.readingAt,
            hasReading: data.usage != nil, now: now)
    }
}

private struct FreshnessLabel: View {
    let freshness: Freshness
    let updatedAt: Date?
    /// Set when a live server can still be holding an old measurement.
    let readingAt: Date?
    let hasReading: Bool
    let now: Date

    private static let currentFor: TimeInterval = 300

    private var content: (Color, String) {
        if case .offline = freshness {} else if let readingAt, now.timeIntervalSince(readingAt) > Self.currentFor {
            return (Theme.signal, "last request \(Numbers.ago(readingAt, now: now))")
        }
        switch freshness {
        case .loading:
            return (Theme.faint, "connecting…")
        case .live:
            return (Theme.good, "live")
        case .polling:
            return (Theme.signal, updatedAt.map { "updated \(Numbers.ago($0, now: now))" } ?? "polling")
        case let .offline(since):
            guard hasReading else { return (Theme.bad, "server offline") }
            return (Theme.bad, "server offline · reading from \(Numbers.ago(readingAt ?? updatedAt ?? since, now: now))")
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(content.0).frame(width: 6, height: 6)
            Text(content.1)
                .font(Theme.small)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }
}

private struct GearMenu: View {
    let supervisor: ServiceSupervisor?
    @State private var launchAtLogin = LoginItem.isEnabled

    var body: some View {
        Menu {
            Toggle("Launch at login", isOn: Binding(
                get: { launchAtLogin },
                set: { on in
                    try? LoginItem.setEnabled(on)
                    launchAtLogin = LoginItem.isEnabled
                }
            ))
            if let supervisor {
                ServiceToggles(supervisor: supervisor)
                Divider()
                Button("Open dashboard") { supervisor.openDashboard() }
                Button("Restart services") { supervisor.restart() }
                Button("Show logs") { supervisor.revealLogs() }
            }
            Divider()
            Button("Quit Claude Notch") {
                Lifecycle.quitReason = "gear menu Quit"
                NSApp.terminate(nil)
            }
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 24, height: 24)
        .help("Settings")
    }
}

private struct ServiceToggles: View {
    @ObservedObject var supervisor: ServiceSupervisor

    var body: some View {
        Toggle("Manage services", isOn: $supervisor.managesServices)
        proxyToggle("Claude proxy", .claude)
        proxyToggle("GPT proxy", .codex)
    }

    /// The app never stops a proxy it did not start, so an external one shows on and locked.
    private func proxyToggle(_ title: String, _ stack: ServiceStack) -> some View {
        let external = supervisor.proxyState(stack) == .running(adopted: true)
        return Toggle(external ? "\(title) (running externally)" : title, isOn: Binding(
            get: { !supervisor.isSwitchedOff(stack) },
            set: { supervisor.setProxy(stack, on: $0) }
        ))
        .disabled(external || !supervisor.managesServices)
    }
}
