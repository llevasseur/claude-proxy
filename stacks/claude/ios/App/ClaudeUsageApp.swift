import SwiftUI

@main
struct ClaudeUsageApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() { WatchLink.shared.start() }

    var body: some Scene {
        WindowGroup { ContentView() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { WatchLink.shared.scheduleRefresh() }
            }
            .backgroundTask(.appRefresh(WatchLink.refreshID)) { await WatchLink.shared.refreshInBackground() }
    }
}
