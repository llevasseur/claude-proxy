import NotchCore
import SwiftUI
import WidgetKit

/// The app's one screen: the server's address, and the reading the widgets show.
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var address = ReadingStore.shared?.address ?? ""
    @State private var addressProblem: String?
    @State private var readings = Readings.empty
    @State private var readAt = Date()
    @State private var problem: String?
    @State private var isLoading = false
    /// Drives the needles, which rest at E while this is false.
    @State private var isOpen = false
    @FocusState private var isEditing: Bool

    var body: some View {
        NavigationStack {
            Form {
                serverSection
                readingSection
            }
            .navigationTitle("Claude Usage")
            .refreshable { await refresh() }
        }
        .onChange(of: scenePhase, initial: true) { previous, phase in
            // Reset on the way back in, not on the way out: iOS shows a picture of the screen as it
            // was left in the app switcher, and a needle at E there would be wrong.
            if previous == .background {
                isOpen = false
                readings = readings.asSaved
                readAt = Date()
            }
            if phase == .active {
                isOpen = true
                Task { await refresh() }
            }
        }
    }

    private var serverSection: some View {
        Section {
            TextField("https://my-mac.my-tailnet.ts.net:8443", text: $address)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($isEditing)
                .onSubmit(save)
                .accessibilityLabel("Server address")
            Button("Save", action: save)
        } header: {
            Text("Server address")
        } footer: {
            if let addressProblem {
                Text(addressProblem).foregroundStyle(.red)
            } else {
                Text(verbatim: "On an iPhone, the Mac's Tailscale address. In the Simulator, http://127.0.0.1:8788.")
            }
        }
    }

    private var readingSection: some View {
        let text = ReadingText(readings: readings, now: readAt)
        return Section {
            if readings.windows.isEmpty {
                Text(isLoading ? "Loading…" : text.noGauges).foregroundStyle(.secondary)
            }
            ForEach(Array(readings.windows.enumerated()), id: \.element.id) { index, window in
                DialRow(window: window, text: text, isOpen: isOpen, index: index)
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
            }
            if let today = readings.cost(.today), let week = readings.cost(.last(days: 7)) {
                HStack {
                    CostColumn(label: "Today", summary: today, showRequests: true)
                    Spacer()
                    CostColumn(label: "7 days", summary: week, showRequests: true)
                }
            }
            Button("Refresh") { Task { await refresh() } }.disabled(isLoading)
        } header: {
            // Above the dials, so an old reading says so without scrolling.
            VStack(alignment: .leading, spacing: 4) {
                Text("Current reading")
                Group {
                    if let footer = text.footer {
                        Text(footer).foregroundStyle(readings.staleSince == nil ? Color.secondary : .orange)
                    }
                    if let problem { Text(problem).foregroundStyle(.red) }
                }
                .font(.footnote)
                // iOS 17 and 18 put headers in capitals.
                .textCase(nil)
            }
        }
    }

    private func save() {
        guard let url = ServerAddress.parse(address) else {
            addressProblem = "Enter a full address that starts with https:// or http://"
            return
        }
        do {
            guard let store = ReadingStore.shared else { throw CocoaError(.fileNoSuchFile) }
            try store.save(address: url)
        } catch {
            addressProblem = "The address could not be saved"
            return
        }
        address = url.absoluteString
        addressProblem = nil
        isEditing = false
        // Before asking the server, which can take ten seconds: the watch can use the address now.
        WatchLink.shared.send(readings.asSaved)
        Task { await refresh() }
    }

    /// Read the server for this screen, then update the watch, the widgets and the control.
    private func refresh() async {
        guard let store = ReadingStore.shared else {
            problem = "This build has no shared storage. Check the App Groups capability."
            return
        }
        isLoading = true
        let result = await store.load()
        readings = result.readings
        problem = result.error
        readAt = Date()
        isLoading = false
        WatchLink.shared.send(readings)
        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18, *) { ControlCenter.shared.reloadAllControls() }
    }
}
