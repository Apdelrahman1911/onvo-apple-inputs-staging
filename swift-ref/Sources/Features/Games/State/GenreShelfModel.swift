import Foundation
import Observation

/// The shelves by genre. An older server does not have them, and then the Store makes them from its list.
@MainActor @Observable
final class GenreShelfModel {
    struct Source: Sendable {
        var cached: @Sendable () async -> [GenreShelf]? = { nil }
        /// Nil when the server does not know the question.
        let load: @Sendable () async throws -> [GenreShelf]?

        static let missing = Source { nil }
    }

    /// Nil as long as nobody sent any.
    private(set) var shelves: [GenreShelf]?
    /// It is known whether there are any.
    private(set) var isSettled = false
    @ObservationIgnored private let source: Source
    @ObservationIgnored private var turn = 0

    init(_ source: Source) { self.source = source }

    func load() async {
        turn += 1
        let current = turn
        if shelves == nil, let saved = await source.cached(), current == turn { shelves = saved }
        do {
            let fresh = try await source.load()
            guard current == turn else { return }
            if fresh != shelves { shelves = fresh }
        } catch {
            // The ones of the last visit stay, and without them the list has to do.
            guard current == turn, !Task.isCancelled else { return }
        }
        isSettled = true
    }
}

extension GamesAPI {
    static let shelfSize = 12

    var shelves: GenreShelfModel.Source {
        let endpoint = Endpoint.get("games/sections", query: ["sort": GameQuery.Sort.popular.rawValue, "limit": String(Self.shelfSize)], cache: true)
        return GenreShelfModel.Source(
            cached: { [client] in await client.cached(endpoint, as: GenreShelves.self)?.sections },
            load: { [client] in
                do {
                    return try await client.request(endpoint, as: GenreShelves.self).sections
                } catch let error as APIError where error.httpStatus == 404 || error.httpStatus == 422 {
                    // The address means a game called "sections" there.
                    return nil
                }
            }
        )
    }
}
