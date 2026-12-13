import AppKit
import Darwin
import NotchCore

/// The app's record of its own life, in `~/Library/Logs/ClaudeNotch/lifecycle.log`.
///
/// The service logs only grow when the app spawns something, so an app that only adopted
/// zellij's processes and then went away left no trace at all. This file records each launch,
/// why a quit was asked for, termination signals, sleep and wake, and the process exit, so a
/// missing app can be dated and explained from the last lines.
enum Lifecycle {
    static var logURL: URL { ServiceConfig.logDirectory.appendingPathComponent("lifecycle.log") }

    /// Set by whoever calls `NSApp.terminate`, so `applicationShouldTerminate` can say why.
    nonisolated(unsafe) static var quitReason: String?
    nonisolated(unsafe) private static var signalSources: [DispatchSourceSignal] = []
    nonisolated(unsafe) private static var workspaceObservers: [NSObjectProtocol] = []

    static func record(_ event: String) {
        let url = logURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        LogFile.rotateIfNeeded(url)
        LogFile.append(LifecycleText.line(event, at: Date(), pid: getpid()), to: url)
    }

    /// Start recording: the launch line, then every hook that can see the app end.
    static func begin() {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "unbundled"
        let arguments = CommandLine.arguments.dropFirst().joined(separator: " ")
        record("launch: version \(version), parent pid \(getppid()), bundle \(Bundle.main.bundlePath)"
            + (arguments.isEmpty ? "" : ", arguments \(arguments)"))

        atexit { Lifecycle.record("process exit") }
        NSSetUncaughtExceptionHandler { exception in
            Lifecycle.record("uncaught exception \(exception.name.rawValue): \(exception.reason ?? "no reason")")
        }
        installSignalHandlers()
        observeWorkspace()
    }

    /// SIGTERM, SIGINT and SIGHUP used to end the process on the spot, skipping
    /// `applicationWillTerminate` and leaving the services it started running. Each is now
    /// recorded and turned into an ordinary quit.
    private static func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                let name = LifecycleText.signalName(sig)
                record("received \(name)")
                quitReason = name
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
            source.resume()
            signalSources.append(source)
        }
    }

    private static func observeWorkspace() {
        let center = NSWorkspace.shared.notificationCenter
        let events: [(Notification.Name, String)] = [
            (NSWorkspace.willPowerOffNotification, "logout, restart or shutdown under way"),
            (NSWorkspace.willSleepNotification, "system going to sleep"),
            (NSWorkspace.didWakeNotification, "system woke"),
            (NSWorkspace.sessionDidResignActiveNotification, "login session went inactive (user switched away)"),
            (NSWorkspace.sessionDidBecomeActiveNotification, "login session active again"),
        ]
        for (name, text) in events {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in record(text) })
        }
    }

    /// Called from `applicationShouldTerminate`: names what asked the app to quit.
    static func recordQuitRequest() {
        if let quitReason {
            record("quit requested: \(quitReason)")
            return
        }
        if let event = NSAppleEventManager.shared().currentAppleEvent,
           event.eventClass == LifecycleText.code("aevt"), event.eventID == LifecycleText.code("quit")
        {
            let reason = event.attributeDescriptor(forKeyword: LifecycleText.code("why?"))?.enumCodeValue
            record("quit requested: \(LifecycleText.quitReason(appleEventReason: reason))")
            return
        }
        record("quit requested: no recorded reason")
    }
}
