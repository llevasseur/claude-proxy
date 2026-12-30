import AppKit
import Combine
import Foundation

enum ServiceState: Equatable {
    case unknown
    case starting
    /// `adopted` means something else started it (a zellij pane, say) and this app must not stop it.
    case running(adopted: Bool)
    case stopped
    /// Switched off by hand.
    case off
    case failed(String)
}

/// Keeps claude's and codex's proxy and server up while the notch app runs. The surface here is a
/// contract with the UI — add to it freely, but do not rename or remove what is declared.
///
/// Quitting: the app delegate must call `stopOwned()` from `applicationWillTerminate` and from
/// the Quit menu action before `NSApp.terminate`. It blocks the main thread for up to a few
/// seconds while it stops the process groups this app started, and touches nothing it adopted.
@MainActor
final class ServiceSupervisor: ObservableObject {
    @Published private(set) var proxy: ServiceState = .unknown
    @Published private(set) var server: ServiceState = .unknown
    /// State of the Vite dev server behind the dashboard. Informational: it is only ever
    /// started on demand, by `openDashboard()`.
    @Published private(set) var admin: ServiceState = .unknown
    @Published private(set) var codexProxy: ServiceState = .unknown
    @Published private(set) var codexServer: ServiceState = .unknown
    /// Whether launch should start anything that is not already answering. Persisted.
    /// Turning it off stops what this app started and stops it spawning more.
    @Published var managesServices: Bool = true {
        didSet {
            guard managesServices != oldValue else { return }
            UserDefaults.standard.set(managesServices, forKey: Self.managesKey)
            guard started else { return }
            if managesServices {
                reconcileAll()
            } else {
                stopOwned()
            }
        }
    }

    /// Stacks whose proxy is switched off. Persisted; their servers keep running.
    @Published private(set) var proxiesOff: Set<ServiceStack> = []

    let proxyPort: Int
    let serverPort: Int
    let adminPort: Int
    let codexProxyPort: Int
    let codexServerPort: Int

    private static let managesKey = "managesServices"
    private static let proxiesOffKey = "proxiesOff"
    private static let tickInterval: TimeInterval = 10
    private static let fastFailureWindow: TimeInterval = 30
    private static let maxFastFailures = 5

    private final class Runtime {
        var process: ManagedProcess?
        var fastFailures = 0
        var gaveUp = false
        var reconciling = false
        var restartTask: Task<Void, Never>?
        var readyTask: Task<Void, Never>?
        /// Something else was running it when we last looked.
        var wasAdopted = false
        /// Consecutive probes an adopted service has failed to answer.
        var missedProbes = 0
    }

    private var runtimes: [ServiceKind: Runtime] = [:]
    private var config: ServiceConfig
    private var timer: Timer?
    private var started = false
    /// Until then nothing of that stack is spawned: something else asked for its ports and is
    /// still binding them.
    private var yieldUntil: [ServiceStack: Date] = [:]

    nonisolated static let releaseRequest = Notification.Name("dev.claude-proxy.notch.release-services")
    nonisolated static let releaseDone = Notification.Name("dev.claude-proxy.notch.services-released")
    private static let yieldGrace: TimeInterval = 90
    /// An adopted service must stay silent this many ticks before we take it over. A `tsx watch`
    /// restart or a pane relaunch is silent for a few seconds, and spawning into that gap would
    /// take the port from the process that is about to want it back.
    private static let adoptedMissesBeforeTakeover = 3

    init() {
        let config = ServiceConfig.load()
        self.config = config
        proxyPort = config.port(.proxy)
        serverPort = config.port(.server)
        adminPort = config.port(.admin)
        codexProxyPort = config.port(.codexProxy)
        codexServerPort = config.port(.codexServer)
        for kind in ServiceKind.allCases { runtimes[kind] = Runtime() }
        if UserDefaults.standard.object(forKey: Self.managesKey) != nil {
            managesServices = UserDefaults.standard.bool(forKey: Self.managesKey)
        }
        let off = UserDefaults.standard.stringArray(forKey: Self.proxiesOffKey) ?? []
        proxiesOff = Set(off.compactMap(ServiceStack.init))
    }

    // MARK: Contract

    /// Probe every port, adopt what answers, and start the rest when `managesServices`.
    func start() {
        guard !started else { return }
        started = true
        // `pnpm zellij` asks for the ports through the installed binary's `--release-services`.
        DistributedNotificationCenter.default().addObserver(
            forName: Self.releaseRequest, object: nil, queue: .main
        ) { [weak self] note in
            // A caller that names no stack means claude's: that is what the flag did first.
            let stack = (note.object as? String).flatMap(ServiceStack.init) ?? .claude
            MainActor.assumeIsolated {
                self?.yieldToExternal(stack)
                DistributedNotificationCenter.default().postNotificationName(
                    Self.releaseDone, object: stack.rawValue, userInfo: nil, deliverImmediately: true
                )
            }
        }
        reconcileAll()
        timer = Timer.scheduledTimer(withTimeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.reconcileAll() }
        }
    }

    /// Stop only what this app started: the whole process group, so pnpm's node goes too.
    /// Blocks up to a few seconds. Safe to call repeatedly and when nothing is owned.
    func stopOwned(_ stacks: [ServiceStack] = ServiceStack.allCases) {
        stopOwned(kinds: ServiceKind.allCases.filter { stacks.contains($0.stack) })
    }

    private func stopOwned(kinds: [ServiceKind]) {
        for kind in kinds { runtimes[kind]?.process?.requestTermination() }
        for kind in kinds {
            guard let runtime = runtimes[kind] else { continue }
            runtime.restartTask?.cancel()
            runtime.restartTask = nil
            runtime.readyTask?.cancel()
            runtime.readyTask = nil
            guard let process = runtime.process else {
                if state(of: kind) == .starting { setState(.stopped, for: kind) }
                continue
            }
            runtime.process = nil
            process.terminateBlocking()
            setState(.stopped, for: kind)
        }
    }

    /// Off stops the proxy only if this app started it. Its clients then get connection errors;
    /// nothing falls back to the provider.
    func setProxy(_ stack: ServiceStack, on: Bool) {
        guard on == proxiesOff.contains(stack) else { return }
        if on { proxiesOff.remove(stack) } else { proxiesOff.insert(stack) }
        UserDefaults.standard.set(proxiesOff.map(\.rawValue).sorted(), forKey: Self.proxiesOffKey)
        guard started else { return }
        let kind = stack.proxy
        if on {
            runtimes[kind]?.wasAdopted = false
            runtimes[kind]?.missedProbes = 0
            runtimes[kind]?.fastFailures = 0
            runtimes[kind]?.gaveUp = false
        } else {
            stopOwned(kinds: [kind])
            if proxyState(stack) != .running(adopted: true) { setState(.off, for: kind) }
        }
        Task { @MainActor in await reconcile(kind) }
    }

    func proxyState(_ stack: ServiceStack) -> ServiceState { state(of: stack.proxy) }

    /// Whether the gear menu shows this proxy as off. One that something else runs counts as on,
    /// whatever the saved choice: the app cannot stop it.
    func isSwitchedOff(_ stack: ServiceStack) -> Bool {
        proxiesOff.contains(stack) && proxyState(stack) != .running(adopted: true)
    }

    /// Hand one stack's ports to whoever asked: stop what this app started and spawn nothing for a
    /// while. Whatever binds the ports next is adopted on the following tick; if nothing does,
    /// or it later goes away for good, the app takes the services back.
    func yieldToExternal(_ stack: ServiceStack) {
        yieldUntil[stack] = Date().addingTimeInterval(Self.yieldGrace)
        stopOwned([stack])
    }

    /// Clear any give-up, stop what this app started, and bring every service up again. A service
    /// that something else started is adopted again rather than restarted: it is not ours to kill.
    func restart() {
        stopOwned()
        // Asked for by hand, so it overrides an earlier hand-over.
        yieldUntil = [:]
        for kind in ServiceKind.allCases {
            runtimes[kind]?.wasAdopted = false
            runtimes[kind]?.missedProbes = 0
            runtimes[kind]?.fastFailures = 0
            runtimes[kind]?.gaveUp = false
        }
        reconcileAll()
    }

    /// Open the web dashboard, starting its dev server first when nothing answers on its port.
    func openDashboard() {
        let url = URL(string: "http://localhost:\(adminPort)/")!
        Task { @MainActor in
            if await Probe.answers(.admin, port: adminPort) {
                setState(.running(adopted: true), for: .admin)
                NSWorkspace.shared.open(url)
                return
            }
            // A second click while Vite is still coming up must not spawn a second one: it
            // would lose the port, and the first would be left running with nothing tracking it.
            guard runtimes[.admin]?.process == nil else { return }
            config = ServiceConfig.load()
            guard spawn(.admin) else { return }
            for _ in 0 ..< 60 {
                try? await Task.sleep(for: .milliseconds(500))
                if await Probe.answers(.admin, port: adminPort) {
                    setState(.running(adopted: false), for: .admin)
                    NSWorkspace.shared.open(url)
                    return
                }
                if runtimes[.admin]?.process == nil { return }
            }
            setState(.failed("The dashboard did not answer on port \(adminPort) within 30 seconds. See \(Self.logURL(.admin).path)."), for: .admin)
        }
    }

    func revealLogs() {
        try? FileManager.default.createDirectory(at: ServiceConfig.logDirectory, withIntermediateDirectories: true)
        NSWorkspace.shared.open(ServiceConfig.logDirectory)
    }

    // MARK: Supervision

    private func state(of kind: ServiceKind) -> ServiceState {
        switch kind {
        case .proxy: proxy
        case .server: server
        case .admin: admin
        case .codexProxy: codexProxy
        case .codexServer: codexServer
        }
    }

    private func setState(_ state: ServiceState, for kind: ServiceKind) {
        switch kind {
        case .proxy: if proxy != state { proxy = state }
        case .server: if server != state { server = state }
        case .admin: if admin != state { admin = state }
        case .codexProxy: if codexProxy != state { codexProxy = state }
        case .codexServer: if codexServer != state { codexServer = state }
        }
    }

    private func port(_ kind: ServiceKind) -> Int {
        switch kind {
        case .proxy: proxyPort
        case .server: serverPort
        case .admin: adminPort
        case .codexProxy: codexProxyPort
        case .codexServer: codexServerPort
        }
    }

    private static func logURL(_ kind: ServiceKind) -> URL {
        ServiceConfig.logDirectory.appendingPathComponent("\(kind.rawValue).log")
    }

    private func reconcileAll() {
        config = ServiceConfig.load()
        for kind in ServiceKind.allCases {
            Task { @MainActor in await reconcile(kind) }
        }
        for kind in ServiceKind.allCases where kind != .admin { LogFile.rotateIfNeeded(Self.logURL(kind)) }
    }

    /// One pass for one service: adopt it if it answers, start it if it does not and we may.
    private func reconcile(_ kind: ServiceKind) async {
        guard let runtime = runtimes[kind], !runtime.reconciling else { return }
        runtime.reconciling = true
        defer { runtime.reconciling = false }

        // A child of ours: it is either still coming up or fine. Its exit arrives separately.
        if let process = runtime.process, process.isRunning {
            if state(of: kind) == .starting, await Probe.answers(kind, port: port(kind)), runtime.process === process {
                setState(.running(adopted: false), for: kind)
            }
            return
        }

        let answering = await Probe.answers(kind, port: port(kind))
        // Something may have spawned or backed off while the probe was out.
        guard runtime.process == nil else { return }

        if answering {
            runtime.gaveUp = false
            runtime.fastFailures = 0
            runtime.restartTask?.cancel()
            runtime.restartTask = nil
            runtime.wasAdopted = true
            runtime.missedProbes = 0
            setState(.running(adopted: true), for: kind)
            return
        }
        if kind == kind.stack.proxy, proxiesOff.contains(kind.stack) {
            setState(.off, for: kind)
            return
        }
        if runtime.restartTask != nil { return }
        if runtime.gaveUp, case .failed = state(of: kind) { return }
        guard managesServices, kind != .admin else {
            setState(.stopped, for: kind)
            return
        }
        if let until = yieldUntil[kind.stack], Date() < until {
            setState(.stopped, for: kind)
            return
        }
        if runtime.wasAdopted {
            runtime.missedProbes += 1
            if runtime.missedProbes < Self.adoptedMissesBeforeTakeover {
                setState(.stopped, for: kind)
                return
            }
            runtime.wasAdopted = false
            runtime.missedProbes = 0
        }
        spawn(kind)
    }

    /// Start `kind` as a child in its own process group. Returns false, and sets `.failed`, when
    /// the configuration cannot start it.
    @discardableResult
    private func spawn(_ kind: ServiceKind) -> Bool {
        guard let runtime = runtimes[kind] else { return false }
        let root: String
        switch config.validatedRoot() {
        case let .success(value): root = value
        case let .failure(problem):
            setState(.failed(problem.message), for: kind)
            return false
        }
        guard let pnpm = config.resolveExecutable("pnpm") else {
            setState(.failed("pnpm not found on PATH \(config.path). Add its directory to path in \(ServiceConfig.configURL.path), or run `pnpm notch:install` from a shell where pnpm works."), for: kind)
            return false
        }

        setState(.starting, for: kind)
        do {
            let process = try ManagedProcess(
                executable: pnpm,
                arguments: kind.pnpmArguments,
                environment: config.childEnvironment(for: kind),
                workingDirectory: root,
                logURL: Self.logURL(kind)
            ) { [weak self] status in
                Task { @MainActor in self?.processExited(kind, status: status) }
            }
            runtime.process = process
            runtime.readyTask?.cancel()
            runtime.readyTask = Task { @MainActor [weak self] in
                // Poll quickly until it answers; the 10 s tick is too slow for the first paint.
                for _ in 0 ..< 300 {
                    try? await Task.sleep(for: .seconds(1))
                    guard let self, !Task.isCancelled, runtime.process === process else { return }
                    if await Probe.answers(kind, port: port(kind)) {
                        if runtime.process === process { setState(.running(adopted: false), for: kind) }
                        return
                    }
                }
            }
            return true
        } catch {
            setState(.failed("\(error)"), for: kind)
            runtime.gaveUp = true
            return false
        }
    }

    private func processExited(_ kind: ServiceKind, status: Int32) {
        guard let runtime = runtimes[kind], let process = runtime.process, !process.isRunning else { return }
        runtime.process = nil
        runtime.readyTask?.cancel()
        runtime.readyTask = nil

        let lastLine = LogFile.lastLine(of: Self.logURL(kind)) ?? "exited with status \(status)"
        guard kind != .admin else {
            setState(status == 0 ? .stopped : .failed(lastLine), for: kind)
            return
        }

        if Date().timeIntervalSince(process.startedAt) >= Self.fastFailureWindow {
            runtime.fastFailures = 0
        } else {
            runtime.fastFailures += 1
        }
        guard managesServices else {
            setState(.stopped, for: kind)
            return
        }
        if runtime.fastFailures >= Self.maxFastFailures {
            runtime.gaveUp = true
            setState(.failed(lastLine), for: kind)
            return
        }
        // 2 s after a long run, then 2, 4, 8, 16 s for consecutive fast failures.
        let delay = runtime.fastFailures == 0 ? 2.0 : min(pow(2.0, Double(runtime.fastFailures)), 30)
        setState(.starting, for: kind)
        runtime.restartTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            runtime.restartTask = nil
            await reconcile(kind)
        }
    }
}
