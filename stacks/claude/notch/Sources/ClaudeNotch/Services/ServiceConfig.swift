import Foundation

/// The stacks whose services this app runs. Each hands its ports over separately, so a zellij
/// session for one does not stop the other's proxy.
enum ServiceStack: String, CaseIterable {
    case claude
    case codex

    var proxy: ServiceKind {
        switch self {
        case .claude: .proxy
        case .codex: .codexProxy
        }
    }
}

/// Which process a runtime manages. `proxy`, `server` and `admin` are claude's. `admin` is the
/// Vite dev server behind the dashboard; it is only ever started on demand by `openDashboard()`.
/// The raw value names the log file.
enum ServiceKind: String, CaseIterable {
    case proxy
    case server
    case admin
    case codexProxy = "codex-proxy"
    case codexServer = "codex-server"

    var stack: ServiceStack {
        switch self {
        case .proxy, .server, .admin: .claude
        case .codexProxy, .codexServer: .codex
        }
    }

    /// The config.json key that moves the port.
    var configKey: String {
        switch self {
        case .proxy: "proxyPort"
        case .server: "serverPort"
        case .admin: "adminPort"
        case .codexProxy: "codexProxyPort"
        case .codexServer: "codexServerPort"
        }
    }

    var displayName: String { rawValue }

    /// Arguments handed to `pnpm`, run with the repository root as cwd.
    var pnpmArguments: [String] {
        switch self {
        case .proxy: ["--filter", "@agent-proxy/claude-proxy", "start"]
        case .server: ["--filter", "@agent-proxy/claude-server", "start"]
        case .admin: ["admin"]
        case .codexProxy: ["--filter", "@agent-proxy/codex-proxy", "start"]
        case .codexServer: ["--filter", "@agent-proxy/codex-server", "start"]
        }
    }

    /// The environment variable each process reads its port from (AGENTS.md, "Ports").
    var portVariable: String {
        switch self {
        case .proxy: "CLAUDE_PROXY_PORT"
        case .server: "CLAUDE_SERVER_PORT"
        case .admin: "ADMIN_PORT"
        case .codexProxy: "CODEX_PROXY_PORT"
        case .codexServer: "CODEX_SERVER_PORT"
        }
    }

    var defaultPort: Int {
        switch self {
        case .proxy: 8787
        case .server: 8788
        case .admin: 5173
        case .codexProxy: 8026
        case .codexServer: 4319
        }
    }
}

/// What the supervisor needs to know about the machine. Read from
/// `~/Library/Application Support/ClaudeNotch/config.json`, with the bundle's Info.plist and a
/// fixed PATH as fallbacks. Re-read on every supervision tick so editing the file takes effect
/// without a relaunch.
struct ServiceConfig {
    static let defaultPath = [
        "/opt/homebrew/bin", "/usr/local/bin", "~/Library/pnpm/bin",
        "/usr/bin", "/bin", "/usr/sbin", "/sbin",
    ].joined(separator: ":")

    /// `NSHomeDirectory()` reads the user record, not `$HOME`, so a scratch `HOME` does not
    /// move it. The selftest sets `CLAUDE_NOTCH_HOME` instead; without that it overwrote the
    /// installed app's real config.
    private static var home: URL {
        let override = ProcessInfo.processInfo.environment["CLAUDE_NOTCH_HOME"] ?? ""
        return URL(fileURLWithPath: override.isEmpty ? NSHomeDirectory() : override, isDirectory: true)
    }

    static var supportDirectory: URL {
        home.appendingPathComponent("Library/Application Support/ClaudeNotch", isDirectory: true)
    }

    static var configURL: URL { supportDirectory.appendingPathComponent("config.json") }

    static var logDirectory: URL {
        home.appendingPathComponent("Library/Logs/ClaudeNotch", isDirectory: true)
    }

    var repoRoot: String?
    var path: String
    /// Ports set explicitly in config.json. Only these are exported to children, so a value in a
    /// stack's own `.env` still wins when config.json says nothing.
    var explicitPorts: [ServiceKind: Int] = [:]
    /// `"launchAgent"` forces the LaunchAgent login mechanism; anything else means automatic.
    var loginItemMechanism: String?

    func port(_ kind: ServiceKind) -> Int { explicitPorts[kind] ?? kind.defaultPort }

    static func load(bundle: Bundle = .main, fileURL: URL = ServiceConfig.configURL) -> ServiceConfig {
        var root = bundle.object(forInfoDictionaryKey: "ClaudeNotchRepoRoot") as? String
        var path = defaultPath
        var ports: [ServiceKind: Int] = [:]
        var mechanism: String?

        if let data = try? Data(contentsOf: fileURL),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
            if let value = object["repoRoot"] as? String, !value.isEmpty { root = value }
            if let value = object["path"] as? String, !value.isEmpty { path = value }
            for kind in ServiceKind.allCases {
                if let value = object[kind.configKey] as? Int { ports[kind] = value }
            }
            mechanism = object["loginItemMechanism"] as? String
        }
        // An unstamped template value (the Info.plist placeholder) counts as no root.
        if let value = root, value.isEmpty || value.hasPrefix("__") { root = nil }
        return ServiceConfig(
            repoRoot: root.map(expand),
            path: expand(path),
            explicitPorts: ports,
            loginItemMechanism: mechanism
        )
    }

    /// Expands `~` in a path or each entry of a PATH-style string.
    static func expand(_ value: String) -> String {
        value.split(separator: ":", omittingEmptySubsequences: false)
            .map { ($0 as NSString).expandingTildeInPath }
            .joined(separator: ":")
    }

    /// The repository root when it is usable, otherwise a message saying what to run.
    func validatedRoot() -> Result<String, ConfigProblem> {
        guard let repoRoot, !repoRoot.isEmpty else {
            return .failure(ConfigProblem("No repo root configured. Run `pnpm notch:install` from the claude-proxy checkout, or set repoRoot in \(Self.configURL.path)."))
        }
        let marker = (repoRoot as NSString).appendingPathComponent("stacks/claude/proxy/proxy.ts")
        guard FileManager.default.fileExists(atPath: marker) else {
            return .failure(ConfigProblem("Repo root \(repoRoot) is not a claude-proxy checkout. Run `pnpm notch:install` again, or fix repoRoot in \(Self.configURL.path)."))
        }
        if repoRoot.contains("/.claude/worktrees/") {
            return .failure(ConfigProblem("Repo root \(repoRoot) is a worktree. Services must run from the main checkout; run `pnpm notch:install` there."))
        }
        return .success(repoRoot)
    }

    /// First executable named `name` on this config's PATH.
    func resolveExecutable(_ name: String) -> String? {
        for directory in path.split(separator: ":") {
            let candidate = (String(directory) as NSString).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    /// The environment children get: this process's, with PATH replaced and any explicit ports set.
    ///
    /// codex's ports are always set. `.env.example` suggests a `CODEX_SERVER_PORT` other than the
    /// code's default, and a server on a port this app does not probe would be started forever.
    func childEnvironment(for kind: ServiceKind) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = path
        if explicitPorts[kind] != nil || kind.stack == .codex {
            environment[kind.portVariable] = String(port(kind))
        }
        return environment
    }
}

struct ConfigProblem: Error, Equatable {
    let message: String
    init(_ message: String) { self.message = message }
}
