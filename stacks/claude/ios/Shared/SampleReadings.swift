#if DEBUG
    import Foundation
    import NotchCore

    /// Claude Notch's sample server answers, for tests and Xcode previews. Read from the Mac's
    /// disk, which works in the Simulator only, and left out of release builds.
    enum SampleReadings {
        static func data(_ name: String) throws -> Data {
            let claude = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            return try Data(contentsOf: claude.appendingPathComponent("notch/Fixtures/\(name)"))
        }

        static func usage() throws -> UsageSnapshot {
            try JSONDecoder().decode(UsageResponse.self, from: data("usage.json")).usage
        }

        static func trends() throws -> [DayDigest] {
            try JSONDecoder().decode(TrendsResponse.self, from: data("trends-7d.json")).digests
        }

        /// 1:05 PM in New York on the day the samples were taken.
        static let date = Date(timeIntervalSince1970: 1_797_098_748)

        static var fresh: Readings {
            .resolve(usage: try? usage(), trends: try? trends(), saved: .empty, now: date)
        }

        static var offline: Readings {
            .resolve(usage: nil, trends: nil, saved: fresh, now: date)
        }
    }
#endif
