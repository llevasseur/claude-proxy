import Darwin
import Foundation

enum SpawnError: Error, CustomStringConvertible {
    case spawn(String, Int32)
    var description: String {
        switch self {
        case let .spawn(what, code): "could not start \(what): \(String(cString: strerror(code)))"
        }
    }
}

/// One child started in its own process group, so `pnpm` and the `node` it spawns can be
/// signalled together. Signalling pnpm alone often leaves node running.
final class ManagedProcess: @unchecked Sendable {
    let pid: pid_t
    let startedAt = Date()
    private let queue = DispatchQueue(label: "dev.claude-proxy.notch.process")
    private var source: DispatchSourceProcess?
    private let lock = NSLock()
    private var exited = false

    /// - Parameters:
    ///   - onExit: called once, off the main thread, after the leader exited and any
    ///     grandchildren left behind were signalled away. Not called after `terminateBlocking`.
    init(
        executable: String,
        arguments: [String],
        environment: [String: String],
        workingDirectory: String,
        logURL: URL,
        onExit: @escaping @Sendable (Int32) -> Void
    ) throws {
        try FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        LogFile.rotateIfNeeded(logURL)
        LogFile.append("--- \(ISO8601DateFormatter().string(from: Date())) start: \(([executable] + arguments).joined(separator: " "))\n", to: logURL)

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_addopen(&actions, 1, logURL.path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        posix_spawn_file_actions_adddup2(&actions, 1, 2)
        posix_spawn_file_actions_addchdir_np(&actions, workingDirectory)

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        // Pgroup 0 makes the child its own group leader, so its pgid equals its pid. The signal
        // reset matters because a GUI process may ignore SIGPIPE and children inherit that.
        var defaults = sigset_t()
        sigfillset(&defaults)
        var mask = sigset_t()
        sigemptyset(&mask)
        posix_spawnattr_setsigdefault(&attributes, &defaults)
        posix_spawnattr_setsigmask(&attributes, &mask)
        posix_spawnattr_setpgroup(&attributes, 0)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK))

        let argv = ([executable] + arguments).map { strdup($0) } + [nil]
        let envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer {
            argv.forEach { free($0) }
            envp.forEach { free($0) }
        }

        var child: pid_t = 0
        let code = posix_spawn(&child, executable, &actions, &attributes, argv, envp)
        guard code == 0 else { throw SpawnError.spawn(executable, code) }
        pid = child

        let source = DispatchSource.makeProcessSource(identifier: child, eventMask: .exit, queue: queue)
        source.setEventHandler { [weak self] in self?.leaderExited(onExit) }
        self.source = source
        source.resume()
    }

    /// Whether anything in the group (leader, pnpm's node, a watcher) is still alive.
    var groupAlive: Bool { killpg(pid, 0) == 0 || errno == EPERM }

    var isRunning: Bool { lock.withLock { !exited } }

    private func leaderExited(_ onExit: @Sendable (Int32) -> Void) {
        guard lock.withLock({ let was = exited; exited = true; return !was }) else { return }
        var status: Int32 = 0
        waitpid(pid, &status, 0)
        source?.cancel()
        source = nil
        // The leader going away does not mean its children did.
        if groupAlive { signalGroupAndWait(grace: 3) }
        onExit(status)
    }

    /// SIGTERM the group without waiting. Sent to several processes before `terminateBlocking`
    /// waits on each, so their grace periods overlap instead of adding up.
    func requestTermination() {
        lock.withLock { exited = true }
        killpg(pid, SIGTERM)
    }

    /// SIGTERM the whole group, wait up to `grace` seconds, then SIGKILL what is left.
    /// Returns once the group is empty or the kill has had its second to land.
    func terminateBlocking(grace: TimeInterval = 4) {
        lock.withLock { exited = true }
        source?.cancel()
        // The leader still needs reaping, since the process source is cancelled.
        signalGroupAndWait(grace: grace)
        var status: Int32 = 0
        waitpid(pid, &status, WNOHANG)
    }

    private func signalGroupAndWait(grace: TimeInterval) {
        killpg(pid, SIGTERM)
        if !waitForGroupExit(seconds: grace) {
            killpg(pid, SIGKILL)
            _ = waitForGroupExit(seconds: 2)
        }
    }

    private func waitForGroupExit(seconds: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            // Reap the leader as soon as it dies, otherwise its zombie keeps the group "alive".
            var status: Int32 = 0
            waitpid(pid, &status, WNOHANG)
            if !groupAlive { return true }
            usleep(50000)
        }
        return !groupAlive
    }
}

enum LogFile {
    static let maxBytes: UInt64 = 5 * 1024 * 1024

    static func append(_ text: String, to url: URL) {
        guard let data = text.data(using: .utf8) else { return }
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
    }

    /// Past ~5 MB the log is copied to `<name>.1` (replacing the old copy) and truncated in
    /// place. Truncating rather than renaming keeps a running child's O_APPEND descriptor valid.
    static func rotateIfNeeded(_ url: URL) {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        guard let size = attributes?[.size] as? UInt64, size > maxBytes else { return }
        let previous = url.appendingPathExtension("1")
        try? FileManager.default.removeItem(at: previous)
        guard (try? FileManager.default.copyItem(at: url, to: previous)) != nil else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            try? handle.truncate(atOffset: 0)
            try? handle.close()
        }
    }

    /// Last non-empty line, ANSI colour codes removed, for a `.failed` message.
    static func lastLine(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let end = try? handle.seekToEnd() else { return nil }
        let start = end > 4096 ? end - 4096 : 0
        try? handle.seek(toOffset: start)
        guard let data = try? handle.readToEnd(), let text = String(data: data, encoding: .utf8) else { return nil }
        let stripped = text.replacingOccurrences(of: "\u{1B}\\[[0-9;]*[A-Za-z]", with: "", options: .regularExpression)
        let line = stripped.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .last { !$0.isEmpty && !$0.hasPrefix("---") }
        return line.map { String($0.prefix(200)) }
    }
}
