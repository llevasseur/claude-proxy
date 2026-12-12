import AppKit

// `uninstall.sh` reaches the login item through here, since SMAppService has no CLI.
if let code = LoginItem.handleCommandLine(CommandLine.arguments) {
    exit(code)
}

// `scripts/zellij.sh` asks the running app for its ports through here.
if let code = ReleaseCommand.handleCommandLine(CommandLine.arguments) {
    exit(code)
}

// One notch, one panel: a second copy would draw over the first and fight it for the ports.
let isPreview = CommandLine.arguments.contains { $0.hasPrefix("--preview") }
if !isPreview, let bundleID = Bundle.main.bundleIdentifier {
    let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
    if !others.isEmpty { exit(0) }
}

// An agent app: no Dock icon, no main menu, one panel in the notch.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
