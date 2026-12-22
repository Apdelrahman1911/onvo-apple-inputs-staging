import Foundation

/// Posts, threads, inbox/sent/bookmarks, and engagement lists (web `posts.ts`).
struct PostsAPI: Sendable {
    let client: APIClient

    /// `GET posts/:id` — full thread (question + answer + flat replies).
    func thread(postId: String) async throws -> [Message] {
        try await client.request(.get("posts/\(postId)", auth: .anonOrUser))
    }

    /// `GET posts` — the global reverse-chronological public feed. Used as the
    /// timeline fallback so the home feed is never empty (or never "ends") when
    /// the personalized fan-out feed is empty/exhausted.
    func explore(cursor: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.request(.get("posts", query: ["cursor": cursor, "limit": String(limit)], auth: .anonOrUser))
    }

    func question(id: String) async throws -> Message? {
        let page: Page<Message> = try await client.request(.get("posts/inbox", query: ["message_id": id]))
        return page.items.first { $0.id == id }
    }

    func inbox(cursor: String? = nil, limit: Int = 20, mediaType: String? = nil, archived: Bool = false) async throws -> Page<Message> {
        try await client.request(.get("posts/inbox", query: [
            "cursor": cursor, "limit": String(limit),
            "media_type": mediaType, "archived": archived ? "1" : nil,
        ], cache: true))
    }

    func bookmarks(cursor: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.request(.get("posts/bookmarks", query: ["cursor": cursor, "limit": String(limit)]))
    }

    /// Pending questions the caller sent (item author = the recipient).
    func sent(cursor: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.request(.get("posts/sent", query: ["cursor": cursor, "limit": String(limit)], cache: true))
    }

    func byCategory(_ category: String, cursor: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.request(.get("posts/category/\(category)", query: ["cursor": cursor, "limit": String(limit)], auth: .anonOrUser))
    }

    func byUser(_ username: String, cursor: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        let user = username.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? username
        return try await client.request(.get("users/\(user)/posts", query: ["cursor": cursor, "limit": String(limit)], auth: .anonOrUser))
    }

    func likers(messageId: String) async throws -> [Author] {
        try await client.request(.get("posts/\(messageId)/likers"))
    }

    func reposters(messageId: String) async throws -> [Author] {
        try await client.request(.get("posts/\(messageId)/reposters"))
    }

    func catalog(_ kind: CatalogKind, query: String) async throws -> [CatalogItem] {
        try await client.request(.get(kind.path, query: ["q": query, "kind": kind == .song ? nil : kind.rawValue]))
    }

    /// Author-originated post (no anonymous question). Prefer `mediaUploadId`
    /// over `mediaUrl` — the API resolves it via Oblien so it can validate
    /// namespace + kind before storing.
    func originate(body: String?, category: String? = nil, mediaType: String? = nil,
                   mediaUrl: String? = nil, mediaUploadId: String? = nil,
                   visibility: String? = nil, media: MediaReference? = nil) async throws -> OriginateResponse {
        try await client.request(.post("posts", body: OriginateBody(
            body: body, category: category,
            media_type: mediaType, media_url: mediaUrl, media_upload_id: mediaUploadId,
            visibility: visibility, media: media)))
    }

    /// Reply within a thread (defaults to the post's answer as parent). When
    /// `isAnonymous`, the reply hides the author (only the post owner can reveal).
    func reply(postId: String, body: String, parentMessageId: String? = nil, isAnonymous: Bool = false) async throws -> Message {
        try await client.request(.post("posts/\(postId)/replies", body: ReplyBody(
            body: body, parent_message_id: parentMessageId.map { $0.numericId }, is_anonymous: isAnonymous)))
    }

    private struct OriginateBody: Encodable {
        let body: String?; let category: String?
        let media_type: String?; let media_url: String?; let media_upload_id: String?
        let visibility: String?
        let media: MediaReference?
    }
    private struct ReplyBody: Encodable { let body: String; let parent_message_id: Int?; let is_anonymous: Bool }
}
