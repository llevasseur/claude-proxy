import AppKit
import Foundation

/// `ClaudeNotch --release-services [claude|codex]`: ask the running app to stop the services of
/// one stack that it started and leave their ports alone for a while, then wait until it says it
/// has. Without a stack it means claude.
///
/// Both stacks' `scripts/zellij.sh` run this before opening their panes. Without it, a notch app that
/// started the proxy and server first holds their ports, and every pane fails with
/// `EADDRINUSE`. Services the app only adopted are not touched, so this is a no-op then.
enum ReleaseCommand {
    static func handleCommandLine(_ arguments: [String]) -> Int32? {
        guard let flag = arguments.firstIndex(of: "--release-services") else { return nil }
        let name = arguments.indices.contains(flag + 1) ? arguments[flag + 1] : ServiceStack.claude.rawValue
        guard let stack = ServiceStack(rawValue: name) else {
            FileHandle.standardError.write(Data("unknown stack \(name): use claude or codex\n".utf8))
            return 2
        }

        let me = ProcessInfo.processInfo.processIdentifier
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: LoginItem.label)
            .contains { $0.processIdentifier != me }
        guard running else { return 0 }

        var released = false
        let center = DistributedNotificationCenter.default()
        let observer = center.addObserver(forName: ServiceSupervisor.releaseDone, object: nil, queue: .main) { note in
            if note.object as? String == stack.rawValue { released = true }
        }
        defer { center.removeObserver(observer) }
        // Stopping a process group can take several seconds per service when one ignores SIGTERM.
        // The request is repeated because an app still launching has no observer yet and a
        // distributed notification is not queued for it; a repeat only extends the hand-over.
        let deadline = Date().addingTimeInterval(25)
        var nextPost = Date()
        while !released, Date() < deadline {
            if Date() >= nextPost {
                center.postNotificationName(ServiceSupervisor.releaseRequest, object: stack.rawValue, userInfo: nil, deliverImmediately: true)
                nextPost = Date().addingTimeInterval(2)
            }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.1))
        }
        if released {
            print("Claude Notch released its \(stack.rawValue) services")
            return 0
        }
        FileHandle.standardError.write(Data("Claude Notch did not confirm releasing its services within 25 seconds\n".utf8))
        return 1
    }
}
