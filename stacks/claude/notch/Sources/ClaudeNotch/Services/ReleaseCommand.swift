import AppKit
import Foundation

/// `ClaudeNotch --release-services`: ask the running app to stop the services it started and
/// leave the ports alone for a while, then wait until it says it has.
///
/// `scripts/zellij.sh` runs this before opening its panes. Without it, a notch app that
/// started the proxy and server first holds their ports, and every pane fails with
/// `EADDRINUSE`. Services the app only adopted are not touched, so this is a no-op then.
enum ReleaseCommand {
    static func handleCommandLine(_ arguments: [String]) -> Int32? {
        guard arguments.contains("--release-services") else { return nil }

        let me = ProcessInfo.processInfo.processIdentifier
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: LoginItem.label)
            .contains { $0.processIdentifier != me }
        guard running else { return 0 }

        var released = false
        let center = DistributedNotificationCenter.default()
        let observer = center.addObserver(forName: ServiceSupervisor.releaseDone, object: nil, queue: .main) { _ in
            released = true
        }
        defer { center.removeObserver(observer) }
        // Stopping a process group can take several seconds per service when one ignores SIGTERM.
        // The request is repeated because an app still launching has no observer yet and a
        // distributed notification is not queued for it; a repeat only extends the hand-over.
        let deadline = Date().addingTimeInterval(25)
        var nextPost = Date()
        while !released, Date() < deadline {
            if Date() >= nextPost {
                center.postNotificationName(ServiceSupervisor.releaseRequest, object: nil, userInfo: nil, deliverImmediately: true)
                nextPost = Date().addingTimeInterval(2)
            }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.1))
        }
        if released {
            print("Claude Notch released its services")
            return 0
        }
        FileHandle.standardError.write(Data("Claude Notch did not confirm releasing its services within 25 seconds\n".utf8))
        return 1
    }
}
