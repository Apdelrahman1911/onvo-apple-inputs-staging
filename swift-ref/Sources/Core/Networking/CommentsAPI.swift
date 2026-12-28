import Foundation

/// The comments on a game page.
struct CommentsAPI: Sendable {
    let client: APIClient

    static let pageSize = 12

    /// Without `parent`: comments on the game, newest first. With it: the replies to one
    /// comment, oldest first.
    func list(_ game: String, parent: String? = nil, limit: Int = pageSize, offset: Int = 0) async throws -> GameDiscussion {
        try await client.request(Self.endpoint(game, parent, limit: limit, offset: offset))
    }

    /// The same as a list that loads page by page. Every page also tells `viewer` who is looking.
    func source(_ game: String, parent: String? = nil,
                viewer: @escaping @Sendable (GameDiscussion.Viewer) async -> Void = { _ in }) -> PageSource<GameComment> {
        PageSource(
            cached: {
                let first = Self.endpoint(game, parent, limit: Self.pageSize, offset: 0)
                guard let known = await client.cached(first, as: GameDiscussion.self) else { return nil }
                await viewer(known.viewer)
                return ListPage(known.page, from: 0)
            },
            load: { position in
                var offset = 0
                if case .offset(let start) = position { offset = start }
                let answer = try await client.reading(Self.endpoint(game, parent, limit: Self.pageSize, offset: offset), as: GameDiscussion.self)
                await viewer(answer.value.viewer)
                return ListPage(answer.value.page, from: offset).saved(after: answer.failure)
            }
        )
    }

    private static func endpoint(_ game: String, _ parent: String?, limit: Int, offset: Int) -> Endpoint {
        .get("games/\(game)/comments", query: ["parent_id": parent, "limit": String(limit), "offset": String(offset)],
             cache: parent == nil && offset == 0)
    }

    /// Returns the ID of the new comment. Sending twice adds two.
    func add(_ text: String, game: String, parent: String? = nil) async throws -> String {
        struct Body: Encodable { let body: String; let parent_id: Int? }
        let body = Body(body: text.trimmed(to: GameLimits.comment), parent_id: parent.map(\.numericId))
        return try await client.request(.post("games/\(game)/comments", body: body), as: IdResponse.self).id
    }

    func setLiked(_ liked: Bool, comment: String, game: String) async throws {
        struct Body: Encodable { let liked: Bool }
        try await client.send(.put("games/\(game)/comments/\(comment)/like", body: Body(liked: liked)))
    }

    /// Also deletes the replies to it.
    func delete(_ comment: String, game: String) async throws {
        try await client.send(.delete("games/\(game)/comments/\(comment)"))
    }
}
