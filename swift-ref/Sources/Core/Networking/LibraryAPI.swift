import Foundation

/// The member's own shelves.
struct LibraryAPI: Sendable {
    let client: APIClient

    enum Shelf: String, Sendable, CaseIterable {
        case saved = "games/library"
        case played = "games/library/played"
    }

    func list(_ shelf: Shelf, _ query: GameQuery = GameQuery(),
              limit: Int = GamesAPI.pageSize, offset: Int = 0) async throws -> Page<Game> {
        try await client.request(Self.endpoint(shelf, query, limit: limit, offset: offset))
    }

    func source(_ shelf: Shelf, _ query: GameQuery = GameQuery()) -> PageSource<Game> {
        .offset(client) { Self.endpoint(shelf, query, limit: GamesAPI.pageSize, offset: $0) }
    }

    private static func endpoint(_ shelf: Shelf, _ query: GameQuery, limit: Int, offset: Int) -> Endpoint {
        .get(shelf.rawValue, query: query.parameters(limit: limit, offset: offset), cache: offset == 0)
    }

    private struct SavedState: Codable { let saved: Bool }

    func isSaved(_ game: String) async throws -> Bool {
        let state: SavedState = try await client.request(.get("games/\(game)/library"))
        return state.saved
    }

    func setSaved(_ saved: Bool, game: String) async throws {
        try await client.send(.put("games/\(game)/library", body: SavedState(saved: saved)))
    }

    /// Counts at most once in 30 minutes. A 409 means that a newer release is live.
    func recordPlay(_ game: String, version: Int) async throws {
        struct Body: Encodable { let version: Int }
        try await client.send(.put("games/\(game)/played", body: Body(version: version)))
    }
}
