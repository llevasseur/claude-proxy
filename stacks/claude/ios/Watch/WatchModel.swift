import Observation
import WidgetKit

/// What the watch app's one screen shows, and the order it asks in: the Mac, then the iPhone.
@MainActor
@Observable
final class WatchModel {
    private(set) var reading = ReadingStore.shared?.savedWatchReading.asOld ?? .empty
    /// What it is waiting for, in words. Nil when it is not.
    private(set) var waiting: String?
    /// False until the iPhone has sent the server's address.
    private(set) var hasAddress = ReadingStore.shared?.phone?.address != nil
    private var isLoading = false

    init() {
        PhoneLink.shared.onChange = { [weak self] in self?.phoneSent() }
    }

    func markOld() { reading = reading.asOld }

    func refresh() async {
        guard !isLoading, let store = ReadingStore.shared else { return }
        isLoading = true
        defer {
            isLoading = false
            waiting = nil
            WidgetCenter.shared.reloadAllTimelines()
        }

        let askedAddress = store.phone?.address
        if askedAddress != nil {
            waiting = "Asking your Mac…"
            if await askMac(store) { return }
        }
        // Whatever the iPhone sent earlier, while it reads a newer one. The widget gets it now too, in
        // case the app is closed before the iPhone answers.
        reading = store.savedWatchReading
        WidgetCenter.shared.reloadAllTimelines()
        waiting = "Asking your iPhone…"
        let answered = await PhoneLink.shared.askPhone()
        hasAddress = store.phone?.address != nil
        // The iPhone may just have sent the first address, or a new one.
        if answered, let address = store.phone?.address, address != askedAddress {
            waiting = "Asking your Mac…"
            if await askMac(store) { return }
        }
        reading = store.savedWatchReading
    }

    /// Less than the widget waits: someone is looking at the screen, and the iPhone is next.
    private func askMac(_ store: ReadingStore) async -> Bool {
        let answer = await store.loadWatchReading(timeout: 8)
        guard answer.route == .direct else { return false }
        reading = answer
        return true
    }

    /// Something came from the iPhone by itself. A direct reading on screen is better.
    private func phoneSent() {
        guard let store = ReadingStore.shared else { return }
        hasAddress = store.phone?.address != nil
        if isLoading || (reading.route == .direct && reading.isCurrent(at: .now)) { return }
        reading = store.savedWatchReading
    }
}
