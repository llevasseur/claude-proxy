import Foundation
import ServiceManagement

/// Launch at login.
///
/// Two mechanisms, one switch:
/// 1. `SMAppService.mainApp`, the supported route on macOS 13+.
/// 2. A per-user LaunchAgent at `~/Library/LaunchAgents/<bundle id>.plist`, used when the first
///    one throws or leaves the app `.notFound`, and when config.json sets
///    `"loginItemMechanism": "launchAgent"`.
///
/// `SMAppService` is unverified for an ad-hoc-signed app built without Xcode: the API needs only
/// a bundle in a normal location, which `~/Applications` is, but Background Task Management
/// keys its records on the bundle and its signature, so a rebuild that changes the ad-hoc
/// signature can leave a stale record and a registration that reports success without launching.
/// The fallback exists so that failure is survivable, not because it is known to occur.
enum LoginItem {
    static let label = "dev.claude-proxy.notch"

    static var launchAgentURL: URL {
        URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    /// True when either mechanism will launch the app at the next login.
    static var isEnabled: Bool {
        // Registered but waiting on approval in System Settings still counts as on: the
        // user asked for it, and showing "off" would invite a second registration.
        SMAppService.mainApp.status == .enabled || SMAppService.mainApp.status == .requiresApproval || FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    /// Which mechanism is active right now, for the UI and the README.
    static var activeMechanism: String {
        if SMAppService.mainApp.status == .enabled { return "SMAppService" }
        if FileManager.default.fileExists(atPath: launchAgentURL.path) { return "LaunchAgent" }
        return "none"
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled { try enable() } else { try disable() }
    }

    private static func enable() throws {
        let forced = ServiceConfig.load().loginItemMechanism == "launchAgent"
        if !forced {
            do {
                try SMAppService.mainApp.register()
                switch SMAppService.mainApp.status {
                case .enabled, .requiresApproval:
                    // `requiresApproval` is the user's pending switch in Login Items; it is not a
                    // failure, and a LaunchAgent on top would launch the app twice once approved.
                    try? removeLaunchAgent()
                    return
                default:
                    break
                }
            } catch {
                // Fall through to the LaunchAgent.
            }
            try? SMAppService.mainApp.unregister()
        }
        try writeLaunchAgent()
    }

    private static func disable() throws {
        var firstError: Error?
        if SMAppService.mainApp.status != .notRegistered && SMAppService.mainApp.status != .notFound {
            do { try SMAppService.mainApp.unregister() } catch { firstError = error }
        }
        do { try removeLaunchAgent() } catch { firstError = firstError ?? error }
        if let firstError { throw firstError }
    }

    private static func writeLaunchAgent() throws {
        guard let executable = Bundle.main.executableURL, Bundle.main.bundleURL.pathExtension == "app" else {
            throw LoginItemError.notAnAppBundle
        }
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable.path],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua",
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try FileManager.default.createDirectory(at: launchAgentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: launchAgentURL, options: .atomic)
        // Deliberately not `launchctl bootstrap`ed: RunAtLoad would start a second copy now.
        // launchd reads the file at the next login.
    }

    private static func removeLaunchAgent() throws {
        guard FileManager.default.fileExists(atPath: launchAgentURL.path) else { return }
        try FileManager.default.removeItem(at: launchAgentURL)
        // No `launchctl bootout` either: when this copy was itself started by that job, bootout
        // would kill it. A job still loaded this session is harmless and gone after logout.
    }

    /// Command-line hook for `scripts/uninstall.sh`, which cannot call SMAppService from bash.
    /// The app entry point should call this first thing and exit with the returned code when it is
    /// non-nil, before creating any UI.
    static func handleCommandLine(_ arguments: [String]) -> Int32? {
        if arguments.contains("--login-item-status") {
            print("login item: \(isEnabled ? "enabled" : "disabled") (\(activeMechanism), SMAppService status \(SMAppService.mainApp.status.rawValue))")
            return 0
        }
        guard arguments.contains("--disable-login-item") else { return nil }
        do {
            try setEnabled(false)
            print("login item disabled")
            return 0
        } catch {
            FileHandle.standardError.write(Data("could not disable login item: \(error)\n".utf8))
            return 1
        }
    }
}

enum LoginItemError: Error, CustomStringConvertible {
    case notAnAppBundle
    var description: String {
        switch self {
        case .notAnAppBundle: "Launch at login needs the installed Claude Notch.app; run `pnpm notch:install`."
        }
    }
}
