import Foundation

/// Wording for the app's own lifecycle log, kept here so it is tested without AppKit.
public enum LifecycleText {
    /// `<ISO-8601 time> [pid] <event>`, newline-terminated.
    public static func line(_ event: String, at date: Date, pid: Int32) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return "\(formatter.string(from: date)) [\(pid)] \(event)\n"
    }

    /// A four-character Apple Event code as its 32-bit value, e.g. `code("quit")`.
    public static func code(_ text: String) -> UInt32 {
        text.utf8.prefix(4).reduce(0) { $0 << 8 | UInt32($1) }
    }

    /// The `keyAEQuitReason` attribute of a quit Apple Event, in words. No attribute means
    /// another process sent a plain quit (`osascript`, `install.sh`, Activity Monitor's Quit).
    public static func quitReason(appleEventReason reason: UInt32?) -> String {
        guard let reason else { return "quit Apple Event from another process (no logout or shutdown reason)" }
        switch reason {
        case code("logo"): return "logout (asked to confirm)"
        case code("rlgo"): return "logout"
        case code("rrst"): return "restart (asked to confirm)"
        case code("rest"): return "restart"
        case code("rsdn"): return "shutdown (asked to confirm)"
        case code("shut"): return "shutdown"
        default: return "quit Apple Event with unrecognised reason \(fourCharacters(reason))"
        }
    }

    public static func signalName(_ signal: Int32) -> String {
        switch signal {
        case 1: "SIGHUP"
        case 2: "SIGINT"
        case 15: "SIGTERM"
        default: "signal \(signal)"
        }
    }

    static func fourCharacters(_ code: UInt32) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((code >> UInt32($0)) & 0xFF) }
        return "'\(String(decoding: bytes, as: UTF8.self))'"
    }
}
