import Foundation

/// A page of adapted `Story` models plus the offset cursor + `has_more` for the
/// story tray's load-on-scroll. (`ArrayPage` requires `Decodable` items; `Story`
/// is adapted from `ApiStory`, so it gets its own page type.)
struct StoriesPage: Sendable {
    let items: [Story]
    let nextCursor: String?
    let hasMore: Bool
}

/// Stories: list/create/remove, views, likes, likers, and comments
/// (web `stories.ts`). `view` is anon-allowed. Raw DTOs are adapted to models.
struct StoriesAPI: Sendable {
    let client: APIClient

    /// One page of the story tray. The backend orders following-first, then the
    /// rest of the platform, with already-seen stories trailing; `meta` carries the
    /// offset cursor + `has_more` for load-on-scroll. (`Story` is adapted from the
    /// DTO, so it isn't `Decodable` — hence a dedicated page type, not `ArrayPage`.)
    func list(cursor: String? = nil, limit: Int = 12) async throws -> StoriesPage {
        let (dtos, meta): ([ApiStory], APIMeta?) = try await client.requestWithMeta(
            .get("stories", query: ["cursor": cursor, "limit": String(limit)], auth: .anonOrUser))
        return StoriesPage(items: dtos.map { $0.toStory() }, nextCursor: meta?.cursor, hasMore: meta?.hasMore ?? false)
    }

    /// A single story by id — used to deep-link a story-activity push into the
    /// viewer. Anon-allowed, mirroring `view`. Same DTO shape as `list`.
    func get(storyId: String) async throws -> Story {
        let dto: ApiStory = try await client.request(.get("stories/\(storyId)", auth: .anonOrUser))
        return dto.toStory()
    }

    func viewers(storyId: String) async throws -> [StoryViewer] {
        let dtos: [StoryViewerDTO] = try await client.request(.get("stories/viewers", query: ["story_id": storyId]))
        return dtos.map { $0.toViewer() }
    }

    func view(storyId: String) async throws {
        _ = try await client.send(.post("stories/views", body: IdNumBody(id: storyId.numericId), auth: .anonOrUser))
    }

    /// Publish a story. Prefer `uploadId` (the file_id from the CDN upload
    /// response) — the API resolves it via Oblien with a namespace + kind
    /// check. `imageUrl` remains accepted as the legacy path.
    func create(imageUrl: String? = nil, uploadId: String? = nil,
                imageId: String? = nil, caption: String? = nil) async throws -> String {
        let r: IdResponse = try await client.request(.post("stories", body: CreateBody(
            image_url: imageUrl, upload_id: uploadId, image_id: imageId, caption: caption)))
        return r.id
    }

    func remove(storyId: String) async throws {
        _ = try await client.send(.delete("stories", body: IdNumBody(id: storyId.numericId)))
    }

    func editCaption(storyId: String, caption: String) async throws {
        _ = try await client.send(.patch("stories/\(storyId)", body: CaptionBody(caption: caption)))
    }

    func like(storyId: String) async throws -> Bool {
        let r: LikedResponse = try await client.request(.post("stories/\(storyId)/likes"))
        return r.liked
    }
    func unlike(storyId: String) async throws -> Bool {
        let r: LikedResponse = try await client.request(.delete("stories/\(storyId)/likes"))
        return r.liked
    }
    func likers(storyId: String) async throws -> [Author] {
        try await client.request(.get("stories/\(storyId)/likers"))
    }

    func comments(storyId: String) async throws -> [StoryComment] {
        try await client.request(.get("stories/\(storyId)/comments"))
    }
    func addComment(storyId: String, body: String, parentCommentId: String? = nil, isAnonymous: Bool = false) async throws -> StoryComment {
        try await client.request(.post("stories/\(storyId)/comments", body: CommentBody(
            body: body, parent_comment_id: parentCommentId.map { $0.numericId }, is_anonymous: isAnonymous)))
    }
    func likeComment(commentId: String) async throws -> Bool {
        let r: LikedResponse = try await client.request(.post("stories/comments/\(commentId)/likes"))
        return r.liked
    }
    func unlikeComment(commentId: String) async throws -> Bool {
        let r: LikedResponse = try await client.request(.delete("stories/comments/\(commentId)/likes"))
        return r.liked
    }

    private struct IdNumBody: Encodable { let id: Int }
    private struct CreateBody: Encodable {
        let image_url: String?; let upload_id: String?; let image_id: String?; let caption: String?
    }
    private struct CaptionBody: Encodable { let caption: String }
    private struct CommentBody: Encodable { let body: String; let parent_comment_id: Int?; let is_anonymous: Bool }
}
