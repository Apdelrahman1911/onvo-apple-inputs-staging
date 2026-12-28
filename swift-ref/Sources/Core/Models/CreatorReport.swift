import Foundation

/// How a game is doing, as `creator/analytics` counts it. Days are those of UTC.
struct CreatorReport: Decodable, Sendable, Equatable {
    struct Metrics: Decodable, Sendable, Equatable {
        var opens = 0, starts = 0, players = 0, seconds = 0
        var guests = 0, free = 0, plus = 0, creators = 0
        var rooms = 0, joins = 0, errors = 0, impressions = 0, returning = 0, saves = 0, ratings = 0, shares = 0

        private enum CodingKeys: String, CodingKey {
            case opens, starts, players, seconds, guests, free, plus, creators, rooms, joins, errors, impressions, returning, saves, ratings, shares
        }

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            func read(_ key: CodingKeys) -> Int { c.read(key, or: 0) }
            (opens, starts, players, seconds) = (read(.opens), read(.starts), read(.players), read(.seconds))
            (guests, free, plus, creators) = (read(.guests), read(.free), read(.plus), read(.creators))
            (rooms, joins, errors, impressions) = (read(.rooms), read(.joins), read(.errors), read(.impressions))
            (returning, saves, ratings, shares) = (read(.returning), read(.saves), read(.ratings), read(.shares))
        }
    }

    struct Day: Decodable, Sendable, Equatable, Identifiable {
        let day: String
        let metrics: Metrics

        var id: String { day }
        var date: Date { Self.format.date(from: day) ?? .distantPast }

        private enum CodingKeys: String, CodingKey { case day }
        private static let format: DateFormatter = {
            let format = DateFormatter()
            format.locale = Locale(identifier: "en_US_POSIX")
            format.timeZone = TimeZone(identifier: "UTC")
            format.dateFormat = "yyyy-MM-dd"
            return format
        }()

        init(from decoder: Decoder) throws {
            day = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .day)
            metrics = try Metrics(from: decoder)
        }
    }

    struct Source: Decodable, Sendable, Equatable, Identifiable {
        /// Where somebody came from. A newer server may know more places.
        let source: String
        let opens: Int
        let starts: Int
        var id: String { source }
    }

    struct Retention: Decodable, Sendable, Equatable, Identifiable {
        let day: Int
        let cohort: Int
        let retained: Int
        var id: Int { day }
        /// Nil until somebody could come back.
        var share: Double? { cohort > 0 ? Double(retained) / Double(cohort) : nil }
    }

    let online: Int
    let totals: Metrics
    let previous: Metrics
    let daily: [Day]
    let sources: [Source]
    let retention: [Retention]

    private enum CodingKeys: String, CodingKey { case online, totals, previous, daily, sources, retention }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        online = c.read(.online, or: 0)
        totals = try c.decode(Metrics.self, forKey: .totals)
        previous = c.read(.previous, or: Metrics())
        daily = c.readList(.daily)
        sources = c.readList(.sources)
        retention = c.readList(.retention)
    }

    /// Nobody opened or played it in this time.
    var isEmpty: Bool { totals.starts == 0 && totals.opens == 0 && totals.impressions == 0 }

    enum Period: Int, CaseIterable, Sendable { case week = 7, month = 30, quarter = 90 }
}

extension BuildAPI {
    /// - Parameter game: nil for all own games together.
    func report(_ game: String?, _ period: CreatorReport.Period) async throws -> CreatorReport {
        var query = ["days": String(period.rawValue)]
        query["game"] = game
        return try await client.request(.get("creator/analytics", query: query, cache: true))
    }
}
