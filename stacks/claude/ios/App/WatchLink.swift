import BackgroundTasks
import NotchCore
import UIKit
import WatchConnectivity

/// The iPhone's end of the line to the watch. It sends the server's address and each reading the
/// app gets, and reads the server when the watch asks.
@MainActor
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()

    /// Kept to send again if the watch app was not installed yet, or the line not ready.
    private var latest: PhoneState?

    /// Call at launch: iOS also starts the app in the background when the watch asks for a reading,
    /// and drops the question if nothing is listening.
    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// iOS keeps only the newest state and delivers it when it chooses, even if the watch app is
    /// closed.
    func send(_ readings: Readings) {
        latest = PhoneState(address: ReadingStore.shared?.address, readings: readings, sentAt: .now)
        push()
    }

    private func push() {
        let session = WCSession.default
        guard let latest, WCSession.isSupported(), session.activationState == .activated, session.isWatchAppInstalled
        else { return }
        // A failure here is retried by the next reading, or when the watch's state changes.
        try? session.updateApplicationContext(latest.message)
    }

    /// Read the server for the watch and send the result, whichever way it went.
    @discardableResult
    private func readForWatch() async -> PhoneState? {
        guard let store = ReadingStore.shared else { return nil }
        // Ask iOS not to suspend the app before the server has answered.
        let task = UIApplication.shared.beginBackgroundTask()
        defer { UIApplication.shared.endBackgroundTask(task) }
        let api = store.address.flatMap(ServerAddress.parse).map { APIClient(baseURL: $0, usageTimeout: 10) }
        send(await store.loadUsage(from: api).readings)
        return latest
    }

    // MARK: Background refresh

    /// Listed in `Config/App-Info.plist`.
    static let refreshID = (Bundle.main.bundleIdentifier ?? "") + ".refresh"

    /// Ask iOS to run the app later so the watch gets a newer reading. iOS decides when, or whether.
    /// Without the watch app the iPhone app does no background work.
    func scheduleRefresh() {
        guard WCSession.isSupported(), WCSession.default.isWatchAppInstalled else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshID)
        request.earliestBeginDate = .now.addingTimeInterval(15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    func refreshInBackground() async {
        guard WCSession.isSupported() else { return }
        // iOS may have just launched the app. Until the line opens nothing can be sent, and the watch
        // app reads as not installed.
        for _ in 0..<25 where WCSession.default.activationState != .activated {
            try? await Task.sleep(for: .milliseconds(200))
        }
        await readForWatch()
        scheduleRefresh()
    }

    // MARK: WCSessionDelegate

    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
    ) {
        Task { @MainActor in push() }
    }

    /// The watch app was installed or removed, or another watch was paired.
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in push() }
    }

    nonisolated func session(
        _ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void
    ) {
        guard PhoneState.isRequest(message) else { return replyHandler([:]) }
        Task { @MainActor in
            let state = await readForWatch()
            replyHandler(state?.message ?? [:])
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// The user switched to another watch: open the line to that one.
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}
