import SwiftUI

@main
struct ClaudeUsageWatchApp: App {
    @State private var model = WatchModel()

    init() { PhoneLink.shared.start() }

    var body: some Scene {
        WindowGroup { WatchContentView(model: model) }
            .backgroundTask(.watchConnectivity) { await PhoneLink.shared.waitForDelivery() }
    }
}
