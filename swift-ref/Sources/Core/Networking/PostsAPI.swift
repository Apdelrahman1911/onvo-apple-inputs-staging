import Foundation

/// Posts, their replies and the people behind the numbers.
struct PostsAPI: Sendable {
    let client: APIClient

    // MARK: Reading

    /// One page of a post with its replies. `focus` opens around one message instead and has no
    /// following page.
    func threadPage(postId: String, cursor: String? = nil, focus: String? = nil) async throws -> ArrayPage<Message> {
        let page = try await client.array(.get("posts/\(postId)", query: [
            "limit": focus == nil ? "30" : "16",
            "cursor": focus == nil ? cursor : nil,
            "focus_id": focus,
        ]), of: Message.self)
        let next = focus == nil && page.hasMore ? page.nextCursor : nil
        return ArrayPage(items: page.items, nextCursor: next, hasMore: next != nil)
    }

    /// The person a post belongs to, also when the viewer can not read the post.
    func owner(postId: String) async throws -> Author {
        try await client.request(.get("posts/\(postId)/owner"))
    }

    /// Posts of a person, with their answers to others when `includeReplies` is set.
    func byUser(_ user: String, cursor: String? = nil, limit: Int = 20, includeReplies: Bool = false) async throws -> Page<Message> {
        try await client.page(Self.byUser(user, cursor, limit: limit, includeReplies: includeReplies))
    }

    func bookmarks(cursor: String? = nil, limit: Int = 20, category: String? = nil) async throws -> Page<Message> {
        try await client.page(Self.bookmarks(cursor, limit: limit, category: category))
    }

    func bookmarksSource(category: String? = nil) -> PageSource<Message> {
        .pages(client) { Self.bookmarks($0, category: category) }
    }

    /// Who liked a post, with the time.
    func likes(messageId: String) async throws -> [Liker] {
        try await client.array(.get("posts/\(messageId)/likers")).items
    }

    /// Who reposted or quoted a post.
    func reposts(messageId: String) async throws -> [Reposter] {
        try await client.array(.get("posts/\(messageId)/reposters")).items
    }

    // MARK: Writing

    func create(_ draft: PostDraft) async throws -> OriginateResponse {
        try await client.request(.post("posts", body: draft))
    }

    /// Answers the post itself, or one message below it. Only the owner of the post learns who
    /// wrote an anonymous reply.
    func reply(postId: String, body: String, parentMessageId: String? = nil, isAnonymous: Bool = false) async throws -> Message {
        struct Body: Encodable { let body: String; let parent_message_id: Int?; let is_anonymous: Bool }
        return try await client.request(.post("posts/\(postId)/replies", body: Body(
            body: body, parent_message_id: try parentMessageId?.wireID(), is_anonymous: isAnonymous)))
    }

    /// Changes the text of a post, a reply or a quote.
    func edit(messageId: String, body: String) async throws {
        try await client.send(.patch("messages/\(messageId)", body: ["body": body]))
    }

    func delete(messageIds: [String]) async throws {
        try await QuestionsAPI(client: client).delete(messageIds)
    }

    enum ViewSource: String, Encodable, Sendable { case share, direct }

    /// Counts a post that was opened. Pass a source when a link led here.
    func opened(postId: String, from source: ViewSource? = nil) async throws {
        struct Body: Encodable { let source: ViewSource? }
        try await client.send(.post("posts/\(postId)/view", body: Body(source: source)))
    }

    // MARK: Endpoints

    private static func byUser(_ user: String, _ cursor: String?, limit: Int = 20, includeReplies: Bool) -> Endpoint {
        .get("users/\(user)/posts", query: ["cursor": cursor, "limit": String(limit),
                                            "include_replies": includeReplies ? "1" : nil])
    }

    private static func bookmarks(_ cursor: String?, limit: Int = 20, category: String?) -> Endpoint {
        .get("posts/bookmarks", query: ["cursor": cursor, "limit": String(limit), "category": category], cache: cursor == nil)
    }
}
