import Darwin
import Foundation

/// Is something answering on a port? Used to adopt services another process already started.
enum Probe {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 2
        configuration.timeoutIntervalForResource = 3
        // Loopback only; never let a system proxy answer for it.
        configuration.connectionProxyDictionary = [:]
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    static func answers(_ kind: ServiceKind, port: Int) async -> Bool {
        switch kind {
        case .server, .codexServer:
            // The dashboard server has a real health route; anything but a 2xx means not ready.
            return await http("http://127.0.0.1:\(port)/api/health", accepting: 200 ..< 300)
        case .proxy, .codexProxy:
            // Neither proxy has a health route of its own: a HEAD is forwarded upstream and a GET is
            // a proxied request. A TCP connect is the only probe that never reaches the provider.
            return await Task.detached { tcpConnect(port: port) }.value
        case .admin:
            // Vite binds `localhost`, which may be ::1 only, so let URLSession try both.
            return await http("http://localhost:\(port)/", accepting: 200 ..< 500)
        }
    }

    static func http(_ string: String, accepting range: Range<Int>) async -> Bool {
        guard let url = URL(string: string) else { return false }
        do {
            let (_, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else { return false }
            return range.contains(http.statusCode)
        } catch {
            return false
        }
    }

    /// Blocking connect to loopback (127.0.0.1, then ::1). Loopback connects return at once,
    /// either connected or refused, so this never waits on a timeout in practice.
    static func tcpConnect(port: Int) -> Bool {
        for host in ["127.0.0.1", "::1"] {
            var hints = addrinfo(ai_flags: AI_NUMERICHOST, ai_family: AF_UNSPEC, ai_socktype: SOCK_STREAM, ai_protocol: 0, ai_addrlen: 0, ai_canonname: nil, ai_addr: nil, ai_next: nil)
            var result: UnsafeMutablePointer<addrinfo>?
            guard getaddrinfo(host, String(port), &hints, &result) == 0, let info = result else { continue }
            defer { freeaddrinfo(result) }
            let descriptor = socket(info.pointee.ai_family, info.pointee.ai_socktype, info.pointee.ai_protocol)
            guard descriptor >= 0 else { continue }
            defer { close(descriptor) }
            var timeout = timeval(tv_sec: 2, tv_usec: 0)
            setsockopt(descriptor, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            if connect(descriptor, info.pointee.ai_addr, info.pointee.ai_addrlen) == 0 { return true }
        }
        return false
    }
}
