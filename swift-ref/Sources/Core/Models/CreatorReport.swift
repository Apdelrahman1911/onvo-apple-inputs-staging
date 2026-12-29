import Foundation

/// How a game is doing, as `creator/analytics` counts it. Days are those of UTC.
struct CreatorReport: Decodable, Sendable, Equatable {
    struct Metrics: Decodable, Sendable, Equatable {
        var opens = 0, starts = 0, players = 0, seconds = 0
        var guests = 0, free = 0, plus = 0, creators = 0
        var multiplayer = 0, memberLikes = 0
        var rooms = 0, joins = 0, errors = 0, impressions = 0, returning = 0, saves = 0, ratings = 0, shares = 0

        private enum CodingKeys: String, CodingKey {
            case opens, starts, players, seconds, guests, free, plus, creators, multiplayer, memberLikes, rooms, joins, errors, impressions, returning, saves, ratings, shares
        }

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            func read(_ key: CodingKeys) -> Int { c.read(key, or: 0) }
            (opens, starts, players, seconds) = (read(.opens), read(.starts), read(.players), read(.seconds))
            (guests, free, plus, creators) = (read(.guests), read(.free), read(.plus), read(.creators))
            (multiplayer, memberLikes) = (read(.multiplayer), read(.memberLikes))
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
        let players: Int?
        var id: String { source }
    }

    struct Game: Decodable, Sendable, Equatable, Identifiable {
        let game: String
        let starts, players, seconds: Int
        var id: String { game }
    }

    struct Version: Decodable, Sendable, Equatable, Identifiable {
        let game: String
        let version, starts, seconds, errors: Int
        var id: String { "\(game)/\(version)" }
    }

    struct Campaign: Decodable, Sendable, Equatable, Identifiable {
        let id: String
        let impressions, interactions, reach, visits: Int
    }

    struct Retention: Decodable, Sendable, Equatable, Identifiable {
        let day: Int
        let cohort: Int
        let retained: Int
        var id: Int { day }
        /// Nil until somebody could come back.
        var share: Double? { cohort > 0 ? Double(retained) / Double(cohort) : nil }
    }

    /// Only starts in this period with measured activity. Total time also includes
    /// sessions that started before the first day.
    struct Timing: Decodable, Sendable, Equatable {
        let measuredStarts: Int
        let measuredSeconds: Int

        func fits(_ totals: Metrics) -> Bool {
            measuredStarts >= 0 && measuredStarts <= totals.starts &&
                measuredSeconds >= measuredStarts && measuredSeconds <= totals.seconds &&
                (measuredStarts > 0 || measuredSeconds == 0)
        }
    }

    let online: Int
    let totals: Metrics
    let timing: Timing?
    let previous: Metrics
    let daily: [Day]
    let games: [Game]
    let versions: [Version]
    let campaigns: [Campaign]
    let sources: [Source]
    let retention: [Retention]

    private enum CodingKeys: String, CodingKey { case online, totals, timing, previous, daily, games, versions, campaigns, sources, retention }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        online = c.read(.online, or: 0)
        totals = try c.decode(Metrics.self, forKey: .totals)
        let measured = c.read(.timing, as: Timing.self)
        timing = measured?.fits(totals) == true ? measured : nil
        previous = c.read(.previous, or: Metrics())
        daily = c.readList(.daily)
        games = c.readList(.games)
        versions = c.readList(.versions)
        campaigns = c.readList(.campaigns)
        sources = c.readList(.sources)
        retention = c.readList(.retention)
    }

    var hasPlaytime: Bool { totals.seconds > 0 }
    var isEmpty: Bool { totals == Metrics() && online == 0 && campaigns.isEmpty }

    enum Period: Int, CaseIterable, Sendable { case week = 7, month = 30, quarter = 90 }
}

extension BuildAPI {
    /// - Parameter game: nil for all own games together.
    func report(_ game: String?, _ period: CreatorReport.Period) async throws -> CreatorReport {
        try await client.request(.get("creator/analytics", query: period.query(game), cache: true))
    }

    /// Older servers only understand a single game, or do not offer the second report yet.
    /// Keep the summary readable during upgrades. Never mask ownership or transport failures.
    func engagement(_ game: String?, _ period: CreatorReport.Period) async throws -> CreatorEngagement? {
        do {
            return try await client.request(.get("creator/analytics/engagement", query: period.query(game)), as: CreatorEngagement.self)
        } catch let error as APIError where error.httpStatus == 404 ||
              (game == nil && (error.code == .validationFailed || error.code == .invalidRequest)) {
            return nil
        }
    }
}

extension CreatorReport.Period {
    func query(_ game: String?) -> [String: String] {
        var query = ["days": String(rawValue)]
        query["game"] = game
        return query
    }
}
