import Foundation
import NotchCore

/// The storage an app and its widget share (an "app group"): the server's address and the last
/// reading. The iPhone and the watch each have their own. Usage and cost are separate files, so a
/// widget that got only one answer never overwrites the other with an older copy.
struct ReadingStore: Sendable {
    let folder: URL

    /// Nil only when the build is missing its app group entitlement.
    static var shared: ReadingStore? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String,
            let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { return nil }
        return ReadingStore(folder: folder)
    }

    func read<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    func write(_ value: some Encodable, _ name: String) throws {
        try JSONEncoder().encode(value).write(to: folder.appendingPathComponent(name), options: .atomic)
    }

    var address: String? { read(String.self, "address.json") }

    func save(address: URL) throws { try write(address.absoluteString, "address.json") }

    var saved: Readings {
        Readings(
            usage: read(Saved<UsageSnapshot>.self, "usage.json"),
            trends: read(Saved<[DayDigest]>.self, "trends.json"))
    }

    /// Ask the server for both readings, save what answered, and fill in the rest from last time.
    func load(from api: NotchAPI?, now: () -> Date = { Date() }) async -> (readings: Readings, error: String?) {
        guard let api else {
            return (.resolve(usage: nil, trends: nil, saved: saved, now: now()), "Set the server's address first")
        }
        async let usageAnswer = Self.result { try await api.usage() }
        async let trendsAnswer = Self.result { try await api.trends(days: 7) }
        let (usage, trends) = await (usageAnswer, trendsAnswer)

        let readings = Readings.resolve(
            usage: try? usage.get(), trends: try? trends.get(), saved: saved, now: now())
        // A failed save only means there is nothing to fall back on later; the numbers still show.
        if !readings.usageFailed { try? write(readings.usage, "usage.json") }
        if !readings.trendsFailed { try? write(readings.trends, "trends.json") }
        return (readings, Self.message(usage) ?? Self.message(trends))
    }

    /// Ask for usage alone: all the watch shows, and a quicker answer when it is waiting.
    func loadUsage(from api: NotchAPI?, now: () -> Date = { Date() }) async -> (readings: Readings, error: String?) {
        guard let api else {
            return (.resolve(usage: nil, trends: nil, saved: saved, now: now()), "Set the server's address first")
        }
        let answer = await Self.result { try await api.usage() }
        let readings = Readings.resolve(usage: try? answer.get(), trends: nil, saved: saved, now: now())
        if !readings.usageFailed { try? write(readings.usage, "usage.json") }
        return (readings, Self.message(answer))
    }

    /// Load from the saved address. Ten seconds each, like the Scriptable widget.
    func load() async -> (readings: Readings, error: String?) {
        let api = address.flatMap(ServerAddress.parse).map {
            APIClient(baseURL: $0, usageTimeout: 10, trendsTimeout: 10)
        }
        return await load(from: api)
    }

    private static func result<T: Sendable>(_ work: @Sendable () async throws -> T) async -> Result<T, Error> {
        do { return .success(try await work()) } catch { return .failure(error) }
    }

    private static func message<T>(_ result: Result<T, Error>) -> String? {
        if case .failure(let error) = result { return APIError.userMessage(for: error) }
        return nil
    }
}
