import NotchCore
import SwiftUI

/// Services pills plus the dashboard link. Values in; the live wrapper below observes
/// the supervisor, and `--preview` passes fixed states.
struct ServicesFooter: View {
    let proxy: ServiceState
    let server: ServiceState
    let proxyPort: Int
    let serverPort: Int
    /// Nil for a provider this app opens no dashboard for.
    let openDashboard: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            ServicePill(name: "proxy", port: proxyPort, state: proxy)
            ServicePill(name: "server", port: serverPort, state: server)
            Spacer()
            if let openDashboard {
                Button(action: openDashboard) {
                    Text("Open dashboard ↗")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(PanelButtonStyle())
            }
        }
        .frame(minHeight: 22)
    }
}

struct LiveServicesFooter: View {
    @ObservedObject var supervisor: ServiceSupervisor
    let provider: UsageProvider

    var body: some View {
        switch provider {
        case .claude:
            ServicesFooter(
                proxy: supervisor.proxy, server: supervisor.server,
                proxyPort: supervisor.proxyPort, serverPort: supervisor.serverPort,
                openDashboard: { supervisor.openDashboard() }
            )
        case .gpt:
            // codex's dashboard shares claude's port 5173, so there is none to open from here.
            ServicesFooter(
                proxy: supervisor.codexProxy, server: supervisor.codexServer,
                proxyPort: supervisor.codexProxyPort, serverPort: supervisor.codexServerPort,
                openDashboard: nil
            )
        }
    }
}

private struct ServicePill: View {
    let name: String
    let port: Int
    let state: ServiceState

    private var dot: (Color, String) {
        switch state {
        case .running(adopted: false): (Theme.good, "\(name) running")
        case .running(adopted: true): (Theme.good, "\(name) running · external")
        case .starting: (Theme.warn, "\(name) starting")
        case .stopped: (Theme.faint, "\(name) stopped")
        case .off: (Theme.faint, "\(name) switched off in the gear menu")
        case .unknown: (Theme.faint, "\(name) not checked yet")
        case let .failed(message): (Theme.bad, message)
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(dot.0).frame(width: 6, height: 6)
            Text(name).foregroundStyle(Theme.text)
            Text(state == .off ? "off" : ":\(String(port))").foregroundStyle(Theme.muted)
        }
        .font(.system(size: 11, weight: .medium).monospacedDigit())
        .padding(.horizontal, 10)
        .frame(height: 22)
        .background(Capsule().fill(Theme.well))
        .help(dot.1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(dot.1)
    }
}

/// Quiet text button that lifts on hover and presses down on click.
struct PanelButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Hoverable(configuration: configuration)
    }

    private struct Hoverable: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false

        var body: some View {
            configuration.label
                .foregroundStyle(hovering ? Theme.text : Theme.muted)
                .padding(.horizontal, 10)
                .frame(height: 22)
                .background(Capsule().fill(Color.white.opacity(hovering ? 0.10 : 0)))
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.12), value: hovering)
                .contentShape(Capsule())
                .onHover { hovering = $0 }
        }
    }
}
