import AppKit
import Foundation

// Harness for ServiceSupervisor. Run it through scripts/supervisor-selftest.sh, which gives it a
// scratch HOME, a fake repo, a fake `pnpm` and spare ports (18787 to 18790). It never touches the
// real config, logs, ports or login items.

setvbuf(stdout, nil, _IOLBF, 0)
let fakeDir = ProcessInfo.processInfo.environment["FAKE_DIR"]!
var failures = 0

func check(_ ok: Bool, _ what: String) {
    print(ok ? "PASS  \(what)" : "FAIL  \(what)")
    if !ok { failures += 1 }
}

func shell(_ path: String, _ args: [String]) -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    try? process.run()
    // Read before waiting: a full pipe (ps -ax is large) would block the child forever.
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(data: data, encoding: .utf8) ?? ""
}

func nodes(_ port: Int) -> Int {
    shell("/usr/bin/pgrep", ["-f", "fake-svc.js \(port)"]).split(separator: "\n").count
}

@MainActor
func waitFor(_ seconds: Double, _ condition: () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(200))
    }
    return condition()
}

func writeConfig(ports: Bool) {
    var object: [String: Any] = [
        "repoRoot": "\(fakeDir)/repo",
        "path": "\(fakeDir)/bin:/opt/homebrew/bin:/usr/bin:/bin",
    ]
    if ports { object["proxyPort"] = 18787; object["serverPort"] = 18788; object["codexProxyPort"] = 18789; object["codexServerPort"] = 18790 }
    let dir = ServiceConfig.supportDirectory
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? JSONSerialization.data(withJSONObject: object).write(to: ServiceConfig.configURL)
}

/// Stop a supervisor for good. Its timer keeps ticking after `stopOwned`, so left managing it
/// would start services again in the middle of a later phase.
@MainActor
func retire(_ supervisor: ServiceSupervisor) {
    supervisor.managesServices = false
    UserDefaults.standard.removeObject(forKey: "managesServices")
}

@MainActor
func run() async {
    // UserDefaults is keyed by the binary's name, not HOME, so reset it first.
    UserDefaults.standard.removeObject(forKey: "managesServices")
    UserDefaults.standard.removeObject(forKey: "proxiesOff")
    writeConfig(ports: true)

    // A. spawn, ready, one node per service
    let a = ServiceSupervisor()
    a.start()
    let up = await waitFor(20) { a.proxy == .running(adopted: false) && a.server == .running(adopted: false) }
    check(up, "A  both services spawn and reach running(adopted: false): proxy=\(a.proxy) server=\(a.server)")
    check(nodes(18787) == 1 && nodes(18788) == 1, "A  one grandchild node per service (pnpm -> sh -> node)")

    // B. the grandchild dies, supervisor restarts the service
    _ = shell("/usr/bin/pkill", ["-f", "fake-svc.js 18788"])
    let gone = await waitFor(5) { a.server != .running(adopted: false) }
    check(gone, "B  server leaves running after its node is killed: \(a.server)")
    let back = await waitFor(25) { a.server == .running(adopted: false) }
    check(back, "B  server restarts by itself: \(a.server)")

    // B2. codex's pair runs beside claude's, and handing claude's ports over leaves it alone
    let codexUp = await waitFor(20) { a.codexProxy == .running(adopted: false) && a.codexServer == .running(adopted: false) }
    check(codexUp, "B2 codex's services spawn too: proxy=\(a.codexProxy) server=\(a.codexServer)")
    a.yieldToExternal(.claude)
    check(nodes(18787) == 0 && nodes(18788) == 0, "B2 yielding claude stops claude's nodes")
    check(nodes(18789) == 1 && nodes(18790) == 1, "B2 yielding claude keeps codex's nodes")
    check(a.codexProxy == .running(adopted: false), "B2 codex's proxy still reads running: \(a.codexProxy)")
    a.restart()
    let again = await waitFor(25) { a.proxy == .running(adopted: false) && a.server == .running(adopted: false) && a.codexServer == .running(adopted: false) }
    check(again, "B2 restart brings every service back: \(a.proxy) \(a.server) \(a.codexServer)")

    // B3. codex's proxy switches off and on alone, and the choice survives restart and relaunch
    a.setProxy(.codex, on: false)
    check(nodes(18789) == 0 && a.codexProxy == .off, "B3 switching codex's proxy off stops it: \(a.codexProxy)")
    check(nodes(18787) == 1 && nodes(18788) == 1 && nodes(18790) == 1, "B3 every other service keeps running")
    check(a.isSwitchedOff(.codex) && !a.isSwitchedOff(.claude), "B3 only codex reads switched off, so only its tab hides")
    a.restart()
    _ = await waitFor(25) { a.proxy == .running(adopted: false) && a.server == .running(adopted: false) && a.codexServer == .running(adopted: false) }
    // Longer than one 10 s tick, which must not bring it back.
    try? await Task.sleep(for: .seconds(12))
    check(nodes(18789) == 0 && a.codexProxy == .off, "B3 it stays off through a restart and a tick: \(a.codexProxy)")
    check(ServiceSupervisor().proxiesOff == [.codex], "B3 a new supervisor remembers the choice")
    a.setProxy(.codex, on: true)
    let codexBack = await waitFor(20) { a.codexProxy == .running(adopted: false) }
    check(codexBack && nodes(18789) == 1, "B3 switching it on starts it: \(a.codexProxy)")
    check(!a.isSwitchedOff(.codex), "B3 codex no longer reads switched off")

    // C. stopOwned reaps the whole tree
    check(nodes(18787) == 1 && nodes(18788) == 1, "C  nodes alive before stop")
    a.stopOwned()
    check(nodes(18787) == 0 && nodes(18788) == 0, "C  stopOwned reaps every grandchild node")
    check(shell("/usr/bin/pgrep", ["-f", "\(fakeDir)/fake-svc.js"]).isEmpty, "C  no fake-svc process left at all")
    check(a.proxy == .stopped && a.server == .stopped, "C  states are stopped")
    try? await Task.sleep(for: .seconds(3))
    check(nodes(18787) == 0 && nodes(18788) == 0, "C  nothing respawns after stopOwned")

    retire(a)

    // D. adoption: an external server on 18788 is adopted and survives stopOwned
    let external = Process()
    external.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/node")
    external.arguments = ["\(fakeDir)/fake-svc.js", "18788"]
    try? external.run()
    try? await Task.sleep(for: .seconds(1))
    let b = ServiceSupervisor()
    b.start()
    let adopted = await waitFor(20) { b.server == .running(adopted: true) && b.proxy == .running(adopted: false) }
    check(adopted, "D  server adopted, proxy spawned: server=\(b.server) proxy=\(b.proxy)")
    check(nodes(18788) == 1, "D  adoption did not spawn a duplicate")
    b.stopOwned()
    check(nodes(18788) == 1 && nodes(18787) == 0, "D  stopOwned left the adopted server, stopped ours")

    // D2. switching off an adopted proxy leaves it running, and reads off once it exits by itself
    b.managesServices = false
    let externalProxy = Process()
    externalProxy.executableURL = external.executableURL
    externalProxy.arguments = ["\(fakeDir)/fake-svc.js", "18789"]
    try? externalProxy.run()
    let proxyAdopted = await waitFor(20) { b.codexProxy == .running(adopted: true) }
    b.setProxy(.codex, on: false)
    try? await Task.sleep(for: .seconds(1))
    check(proxyAdopted && nodes(18789) == 1 && b.codexProxy == .running(adopted: true), "D2 switching off leaves an adopted proxy running: \(b.codexProxy)")
    check(!b.isSwitchedOff(.codex), "D2 an adopted proxy never reads switched off")
    externalProxy.terminate()
    externalProxy.waitUntilExit()
    let nowOff = await waitFor(15) { b.codexProxy == .off }
    check(nowOff, "D2 once it exits, the proxy reads off: \(b.codexProxy)")
    check(b.isSwitchedOff(.codex), "D2 once it exits, codex reads switched off")
    b.setProxy(.codex, on: true)
    retire(b)
    external.terminate()
    external.waitUntilExit()

    // E. repeated fast failure gives up with the last log line
    FileManager.default.createFile(atPath: "\(fakeDir)/fail", contents: nil)
    let c = ServiceSupervisor()
    c.start()
    let failed = await waitFor(70) {
        if case .failed = c.server { return true } else { return false }
    }
    check(failed, "E  gives up after 5 fast failures: server=\(c.server)")
    if case let .failed(message) = c.server { check(message.contains("boom"), "E  failure message is the last log line: \(message)") }
    c.stopOwned()
    retire(c)
    try? FileManager.default.removeItem(atPath: "\(fakeDir)/fail")

    // F. read-only adoption against whatever really runs on the default ports
    writeConfig(ports: false)
    UserDefaults.standard.set(false, forKey: "managesServices")
    let d = ServiceSupervisor()
    check(d.managesServices == false, "F  managesServices persisted as false")
    d.start()
    _ = await waitFor(6) { d.server != .unknown && d.proxy != .unknown }
    print("INFO  default ports: proxy=\(d.proxy) server=\(d.server)")
    d.stopOwned()
    UserDefaults.standard.removeObject(forKey: "managesServices")

    print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
    exit(failures == 0 ? 0 : 1)
}

Task { @MainActor in await run() }
RunLoop.main.run()
