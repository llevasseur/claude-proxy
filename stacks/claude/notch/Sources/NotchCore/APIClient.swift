import Foundation

public enum APIError: Error, Equatable {
    case http(Int)
    case badResponse
    case decoding

    /// A short message fit for a line of panel text.
    public static func userMessage(for error: Error) -> String {
        if let e = error as? APIError {
            switch e {
            case .http(let code): return "Server error (\(code))"
            case .badResponse, .decoding: return "Unexpected response"
            }
        }
        if let u = error as? URLError {
            switch u.code {
            case .timedOut: return "Server timed out"
            case .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet,
                .secureConnectionFailed:
                return "Server unreachable"
            default: return "Request failed"
            }
        }
        if error is DecodingError { return "Unexpected response" }
        return "Request failed"
    }
}

/// What the store needs from the server. A protocol so tests can answer without a network.
public protocol NotchAPI: Sendable {
    func usage() async throws -> UsageSnapshot
    /// Trailing `days` digests ending today, oldest first. Idle days may be absent.
    func trends(days: Int) async throws -> [DayDigest]
}

public struct APIClient: NotchAPI {
    public let baseURL: URL
    public let provider: UsageProvider
    public var usageTimeout: TimeInterval
    public var trendsTimeout: TimeInterval
    private let session: URLSession

    public init(
        baseURL: URL, provider: UsageProvider = .claude, usageTimeout: TimeInterval = 4, trendsTimeout: TimeInterval = 20
    ) {
        self.baseURL = baseURL
        self.provider = provider
        self.usageTimeout = usageTimeout
        self.trendsTimeout = trendsTimeout
        let cfg = URLSessionConfiguration.ephemeral
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.waitsForConnectivity = false
        self.session = URLSession(configuration: cfg)
    }

    func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        var c = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) ?? URLComponents()
        let base = c.path.hasSuffix("/") ? String(c.path.dropLast()) : c.path
        c.path = base + path
        c.queryItems = query.isEmpty ? nil : query
        return c.url ?? baseURL
    }

    private func get<T: Decodable>(_ type: T.Type, url: URL, timeout: TimeInterval) async throws -> T {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.setValue("application/json", forHTTPHeaderField: "accept")
        let (data, resp) = try await session.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw APIError.badResponse }
        guard (200..<300).contains(http.statusCode) else { throw APIError.http(http.statusCode) }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding
        }
    }

    public func usage() async throws -> UsageSnapshot {
        try await get(UsageResponse.self, url: url("/api/usage"), timeout: usageTimeout).usage
    }

    public func trends(days: Int) async throws -> [DayDigest] {
        let n = min(max(days, 1), CostAggregator.maxDays)
        return try await get(
            TrendsResponse.self, url: url(provider.digestsPath, query: [URLQueryItem(name: "days", value: String(n))]),
            timeout: trendsTimeout
        ).digests
    }
}
