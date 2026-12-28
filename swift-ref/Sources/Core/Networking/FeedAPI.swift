import Foundation

/// The feeds, and what the ranking learns from this person.
struct FeedAPI: Sendable {
    let client: APIClient

    /// `refresh` puts new posts and new replies first. It works on the first page only.
    func home(cursor: String? = nil, category: String? = nil, refresh: Bool = false, limit: Int = 20) async throws -> Page<Message> {
        try await client.page(Self.home(cursor, category: category, refresh: refresh, limit: limit))
    }

    /// People the viewer follows, newest first.
    func following(cursor: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.page(Self.following(cursor, limit: limit))
    }

    /// Public posts that share a game or a room, newest first.
    func games(cursor: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.page(Self.games(cursor, limit: limit))
    }

    /// Every public post, newest first. Guests can read it.
    func latest(cursor: String? = nil, category: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.page(.get("posts", query: ["cursor": cursor, "category": category, "limit": String(limit)]))
    }

    func category(_ category: String, cursor: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.page(Self.category(category, cursor, limit: limit))
    }

    func homeSource(category: String? = nil) -> PageSource<Message> {
        .pages(client) { Self.home($0, category: category) }
    }

    func followingSource() -> PageSource<Message> { .pages(client) { Self.following($0) } }

    func gamesSource() -> PageSource<Message> { .pages(client) { Self.games($0) } }

    func categorySource(_ category: String) -> PageSource<Message> { .pages(client) { Self.category(category, $0) } }

    /// "Not interested", and taking it back.
    @discardableResult
    func setHidden(_ hidden: Bool, postId: String) async throws -> Bool {
        struct State: Codable { let hidden: Bool }
        return try await client.request(.put("feed/hidden/\(postId)", body: State(hidden: hidden)), as: State.self).hidden
    }

    /// Posts that were on screen. They move down in the next feed.
    func markSeen(_ messageIds: [String]) async throws {
        for batch in messageIds.batches(of: 200) {
            try await client.send(.post("feed/seen", body: IdsBody(batch)))
        }
    }

    func record(_ events: [FeedEvent]) async throws {
        struct Body: Encodable { let events: [FeedEvent] }
        for batch in events.batches(of: 500) {
            try await client.send(.post("feed/events", body: Body(events: batch)))
        }
    }

    // MARK: Endpoints

    private static func home(_ cursor: String?, category: String?, refresh: Bool = false, limit: Int = 20) -> Endpoint {
        .get("feed/home", query: ["cursor": cursor, "category": category, "limit": String(limit),
                                  "refresh": refresh && cursor == nil ? "true" : nil],
             cache: cursor == nil && !refresh)
    }

    private static func following(_ cursor: String?, limit: Int = 20) -> Endpoint {
        .get("feed/following", query: ["cursor": cursor, "limit": String(limit)], cache: cursor == nil)
    }

    private static func games(_ cursor: String?, limit: Int = 20) -> Endpoint {
        .get("posts", query: ["cursor": cursor, "limit": String(limit), "media_type": "game"], cache: cursor == nil)
    }

    private static func category(_ category: String, _ cursor: String?, limit: Int = 20) -> Endpoint {
        .get("posts/category/\(category)", query: ["cursor": cursor, "limit": String(limit)], cache: cursor == nil)
    }
}

/// One thing a person did with a post in a feed.
struct FeedEvent: Encodable, Sendable, Equatable {
    enum Kind: String, Encodable, Sendable { case impression, dwell, open, click }

    /// The message id of the post.
    let id: Int
    let type: Kind
    /// Only for `dwell`.
    var dwell_ms: Int?
}

extension Array {
    /// Whole parts of at most `size` elements, in order.
    func batches(of size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
