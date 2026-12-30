import AppKit
import NotchCore

/// Owns one store per provider, the supervisor and the panel.
///
/// `--preview` uses fixture state, skips the supervisor, and opens pinned-expanded for
/// screenshots; `--preview-collapsed` does the same but stays in the idle notch. `--provider gpt` opens on
/// that tab without changing the remembered one. With a preview, `--proxy-off gpt` (repeatable) draws
/// that provider's proxy as switched off.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var stores: [NotchStore] = []
    private var supervisor: ServiceSupervisor?
    private var controller: NotchController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let args = CommandLine.arguments
        let collapsedPreview = args.contains("--preview-collapsed")
        let preview = collapsedPreview || args.contains("--preview")

        // The supervisor comes first: it owns the configured server ports, and each store must
        // read the same one or it polls a port nothing of ours answers on.
        let supervisor = preview ? nil : ServiceSupervisor()
        self.supervisor = supervisor
        let claude: NotchStore
        let gpt: NotchStore
        if let supervisor, let claudeURL = URL(string: "http://127.0.0.1:\(supervisor.serverPort)"),
           let gptURL = URL(string: "http://127.0.0.1:\(supervisor.codexServerPort)")
        {
            claude = NotchStore(baseURL: claudeURL)
            gpt = NotchStore(provider: .gpt, baseURL: gptURL)
        } else {
            claude = NotchStore.preview()
            gpt = NotchStore.preview(provider: .gpt)
        }
        stores = [claude, gpt]
        if let supervisor {
            // `scripts/zellij.sh` launches the app this way when it was not running, so it
            // spawns nothing while the panes it is about to open bind the ports.
            if args.contains("--yield-services") {
                Lifecycle.record("launched with --yield-services: starting nothing for the hand-over window")
                supervisor.yieldToExternal(.claude)
            }
            supervisor.start()
            for store in stores { store.start() }
            enableLoginItemOnFirstRun()
        }

        let controller = NotchController()
        if let i = args.firstIndex(of: "--provider"), i + 1 < args.count, let provider = UsageProvider(rawValue: args[i + 1]) {
            controller.showWithoutRemembering(provider)
        }
        controller.onOpen = { [weak self] in self?.stores.forEach { $0.panelDidOpen() } }
        controller.onClose = { [weak self] in self?.stores.forEach { $0.panelDidClose() } }
        if let supervisor {
            controller.install(
                rootView: LiveNotchRootView(controller: controller, claude: claude, gpt: gpt, supervisor: supervisor))
        } else {
            let off = zip(args, args.dropFirst()).filter { $0.0 == "--proxy-off" }.compactMap { UsageProvider(rawValue: $0.1) }
            controller.install(
                rootView: NotchRootView(
                    controller: controller, claude: claude, gpt: gpt, supervisor: nil, usesFixtures: true,
                    switchedOff: Set(off)))
        }
        self.controller = controller

        // `--open` starts pinned open on live data, so a snapshot can show real numbers.
        if (preview && !collapsedPreview) || args.contains("--open") {
            controller.openPinned()
        }

        // `--snapshot <file.png>`: write the panel's own pixels once motion has settled.
        // Needs no screen-recording permission, so it works where `screencapture` cannot.
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            let path = args[i + 1]
            // Live data needs the first usage and cost answers to land before the picture.
            DispatchQueue.main.asyncAfter(deadline: .now() + (preview ? 1.5 : 5)) { [weak controller] in
                controller?.writeSnapshot(to: URL(fileURLWithPath: path))
            }
        }
    }

    /// Launch at login is on by default, but asked for only once: after that the gear menu's
    /// toggle is the user's answer, and turning it off must stick across launches. Only an
    /// installed bundle registers, so `swift run` never leaves a login item behind.
    private func enableLoginItemOnFirstRun() {
        let key = "didOfferLoginItem"
        guard Bundle.main.bundleIdentifier != nil, !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        try? LoginItem.setEnabled(true)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if supervisor != nil { Lifecycle.recordQuitRequest() }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        if supervisor != nil { Lifecycle.record("terminating: stopping the services this app started") }
        for store in stores { store.stop() }
        supervisor?.stopOwned()
    }
}
