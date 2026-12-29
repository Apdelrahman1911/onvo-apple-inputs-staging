import Foundation

/// The Store and game pages.
struct GamesAPI: Sendable {
    let client: APIClient

    static let pageSize = 24

    // MARK: Catalog

    func list(_ query: GameQuery = GameQuery(), limit: Int = pageSize, offset: Int = 0) async throws -> Page<Game> {
        try await client.request(Self.catalog(query, limit: limit, offset: offset))
    }

    /// The same as a list that loads page by page.
    func source(_ query: GameQuery = GameQuery()) -> PageSource<Game> {
        .offset(client) { Self.catalog(query, limit: Self.pageSize, offset: $0) }
    }

    /// Ordered Store banners. The first page is the complete selection.
    var featured: PageSource<Game> {
        .offset(client) { _ in .get("games/discover/featured", cache: true) }
    }

    /// Published games by ID, in the order of the server. At most 24.
    func cards(_ ids: [String]) async throws -> [Game] {
        let ids = ids.filter(GameID.isValid).prefix(GameLimits.directoryGames)
        guard !ids.isEmpty else { return [] }
        let page: Page<Game> = try await client.request(.get("games", query: [
            "games": ids.joined(separator: ","), "limit": String(ids.count),
        ], cache: true))
        return page.items
    }

    private static func catalog(_ query: GameQuery, limit: Int, offset: Int) -> Endpoint {
        .get("games", query: query.parameters(limit: limit, offset: offset), cache: offset == 0)
    }

    // MARK: One game

    /// A Store game, or the page behind a private link. A link is never cached, because its
    /// creator can turn it off at any time. Without `cache` a failure stays visible.
    func card(_ id: String, cache: Bool = true) async throws -> Game {
        if GameID.isLink(id) { return try await client.request(.get("games/\(id)/live")) }
        return try await client.request(.get("games/\(id)", cache: cache))
    }

    /// The card as the server has it now. It is kept for `savedCard`, but never comes from there.
    func freshCard(_ id: String) async throws -> Game {
        if GameID.isLink(id) { return try await card(id) }
        return try await client.fresh(.get("games/\(id)", cache: true))
    }

    /// The card of the last visit. A link may have been turned off, so nothing is kept of it.
    func savedCard(_ id: String) async -> Game? {
        GameID.isLink(id) ? nil : await client.cached(.get("games/\(id)", cache: true))
    }

    /// The files of the live release. Check them against `sha256` before running them.
    func package(_ id: String) async throws -> GamePackage {
        try await client.request(.get("games/\(id)/play"))
    }

    /// Only the creator can do it. A profile has room for `GamePin.limit` games, and the next one replaces the oldest.
    ///
    /// - Parameter note: the words next to it. Without this argument the game comes first, also when it is pinned already. With
    ///   it a pinned game keeps its place, and an empty note takes the words away.
    /// - Returns: all pins of the profile, the newest first.
    @discardableResult
    func setPinned(_ pinned: Bool, note: String? = nil, game: String) async throws -> [GamePin] {
        struct Body: Encodable { let pinned: Bool; let note: String? }
        struct Answer: Decodable { let pins: [GamePin]? }
        let answer: Answer = try await client.request(.put("games/\(game)/pin", body: Body(pinned: pinned, note: note)))
        // Servers from before 4.0 know one pin.
        return answer.pins ?? (pinned ? [GamePin(game: game, note: nil)] : [])
    }

    // MARK: Reports

    /// Arrives with the creator as a direct message under the name of the game.
    /// - Parameter id: the same for another try of the same words.
    func sendFeedback(_ text: String, about game: String, id: UUID) async throws {
        struct Body: Encodable { let body, client_id: String }
        try await client.send(.post("games/\(game)/feedback", body: Body(body: text, client_id: id.uuidString.lowercased())))
    }

    enum ReportTarget: Sendable, Hashable { case game, comment(String), room(String) }

    func report(_ target: ReportTarget, game: String, reason: String) async throws {
        // The server refuses `null`, so the IDs that do not apply are left out.
        struct Body: Encodable {
            let reason: String
            var comment_id: Int?
            var room_id: String?
        }
        var body = Body(reason: reason.trimmed(to: GameLimits.reportReason))
        switch target {
        case .game: break
        case .comment(let id): body.comment_id = id.numericId
        case .room(let id): body.room_id = id
        }
        try await client.send(.post("games/\(game)/reports", body: body))
    }
}
