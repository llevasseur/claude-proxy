import WatchConnectivity
import WidgetKit

/// The watch's end of the line to the iPhone. Whatever arrives is saved where the widget can read
/// it too.
@MainActor
final class PhoneLink: NSObject, WCSessionDelegate {
    static let shared = PhoneLink()

    /// Called after something new from the iPhone was saved.
    var onChange: (() -> Void)?

    func start() {
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Have the iPhone app read the server now. iOS starts it in the background if it is closed.
    /// False when the iPhone is out of reach or does not answer.
    func askPhone() async -> Bool {
        let session = WCSession.default
        // The line takes a moment to open after launch.
        for _ in 0..<15 where !session.isReachable { try? await Task.sleep(for: .milliseconds(200)) }
        guard session.isReachable else { return false }
        let (answers, answer) = AsyncStream.makeStream(of: PhoneState?.self)
        // Longer than the iPhone's own ten seconds for the server.
        let timeout = Task {
            try await Task.sleep(for: .seconds(15))
            answer.yield(nil)
        }
        defer { timeout.cancel() }
        session.sendMessage(
            PhoneState.request,
            replyHandler: { answer.yield(PhoneState(message: $0)) },
            errorHandler: { _ in answer.yield(nil) })
        guard let state = await answers.first(where: { _ in true }) ?? nil else { return false }
        receive(state)
        return true
    }

    /// watchOS woke the app because something arrived. Stay awake until it has been handed over.
    func waitForDelivery() async {
        let session = WCSession.default
        for _ in 0..<25 where session.activationState != .activated || session.hasContentPending {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private func receive(_ state: PhoneState) {
        guard ReadingStore.shared?.save(phone: state) == true else { return }
        WidgetCenter.shared.reloadAllTimelines()
        onChange?()
    }

    // MARK: WCSessionDelegate

    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
    ) {
        // Anything that came while the app was closed.
        guard let state = PhoneState(message: session.receivedApplicationContext) else { return }
        Task { @MainActor in
            if state != ReadingStore.shared?.phone { receive(state) }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        guard let state = PhoneState(message: context) else { return }
        Task { @MainActor in receive(state) }
    }
}
