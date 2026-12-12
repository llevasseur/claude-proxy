import Foundation

/// One dispatched server-sent event.
public struct SSEEvent: Equatable, Sendable {
    public var name: String
    public var data: String
}

/// Incremental parser for the `text/event-stream` framing: `event:` / `data:` lines, a
/// blank line dispatches, lines starting `:` are comments (the server's `: keep-alive`).
public struct SSEParser {
    private var name = ""
    private var data: [String] = []

    public init() {}

    /// Feed one line without its newline. Returns an event when a blank line completes one.
    public mutating func feed(line raw: String) -> SSEEvent? {
        var line = raw
        if line.hasSuffix("\r") { line.removeLast() }
        if line.isEmpty {
            defer { name = ""; data = [] }
            guard !data.isEmpty else { return nil }
            return SSEEvent(name: name.isEmpty ? "message" : name, data: data.joined(separator: "\n"))
        }
        if line.hasPrefix(":") { return nil }
        let field: Substring
        var value: Substring
        if let i = line.firstIndex(of: ":") {
            field = line[..<i]
            value = line[line.index(after: i)...]
            if value.hasPrefix(" ") { value = value.dropFirst() }
        } else {
            field = Substring(line)
            value = ""
        }
        switch field {
        case "event": name = String(value)
        case "data": data.append(String(value))
        default: break
        }
        return nil
    }
}

public enum UsageStreamEvent: Sendable, Equatable {
    /// Headers arrived with 200: the stream is up (the first frame follows immediately).
    case connected
    case usage(UsageSnapshot)
}

public protocol UsageStreaming: Sendable {
    /// One connection attempt. Finishes (normally or with an error) when the connection ends.
    func events() -> AsyncThrowingStream<UsageStreamEvent, Error>
}

/// `GET /api/usage/stream`. The server sends `event: snapshot` straight after the headers,
/// then `event: update` whenever the payload changes, plus a `: keep-alive` comment every 25s.
public struct SSEClient: UsageStreaming {
    public let url: URL
    private let session: URLSession

    public init(baseURL: URL, idleTimeout: TimeInterval = 75) {
        var c = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) ?? URLComponents()
        let base = c.path.hasSuffix("/") ? String(c.path.dropLast()) : c.path
        c.path = base + "/api/usage/stream"
        self.url = c.url ?? baseURL
        let cfg = URLSessionConfiguration.ephemeral
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        // Idle timeout between bytes: the 25s heartbeat keeps a healthy stream under it, a
        // silent dead one trips it and the store reconnects.
        cfg.timeoutIntervalForRequest = idleTimeout
        cfg.timeoutIntervalForResource = 24 * 3600
        self.session = URLSession(configuration: cfg)
    }

    public func events() -> AsyncThrowingStream<UsageStreamEvent, Error> {
        let session = self.session
        var req = URLRequest(url: url)
        req.setValue("text/event-stream", forHTTPHeaderField: "accept")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let request = req
        return AsyncThrowingStream { cont in
            let task = Task {
                do {
                    let (bytes, resp) = try await session.bytes(for: request)
                    guard let http = resp as? HTTPURLResponse else { throw APIError.badResponse }
                    guard http.statusCode == 200 else { throw APIError.http(http.statusCode) }
                    cont.yield(.connected)
                    var parser = SSEParser()
                    var buf: [UInt8] = []
                    let decoder = JSONDecoder()
                    // Split on bytes: `bytes.lines` drops blank lines, and a blank line is
                    // what ends an event.
                    for try await byte in bytes {
                        if byte != 0x0A { buf.append(byte); continue }
                        let line = String(decoding: buf, as: UTF8.self)
                        buf.removeAll(keepingCapacity: true)
                        guard let ev = parser.feed(line: line), ev.name == "snapshot" || ev.name == "update" else {
                            continue
                        }
                        // A frame that does not parse is dropped; the next one re-syncs.
                        if let r = try? decoder.decode(UsageResponse.self, from: Data(ev.data.utf8)) {
                            cont.yield(.usage(r.usage))
                        }
                    }
                    cont.finish()
                } catch {
                    cont.finish(throwing: error)
                }
            }
            cont.onTermination = { _ in task.cancel() }
        }
    }
}
