import Foundation

/// Likes + bookmarks (web `engage.ts`). Numeric `message_id` in the body.
struct EngageAPI: Sendable {
    let client: APIClient

    func like(messageId: String) async throws -> Bool {
        let r: LikedResponse = try await client.request(.post("likes", body: MessageIdBody(message_id: messageId.numericId)))
        return r.liked
    }
    func unlike(messageId: String) async throws -> Bool {
        let r: LikedResponse = try await client.request(.delete("likes", body: MessageIdBody(message_id: messageId.numericId)))
        return r.liked
    }
    func bookmark(messageId: String) async throws -> Bool {
        let r: BookmarkedResponse = try await client.request(.post("bookmarks", body: MessageIdBody(message_id: messageId.numericId)))
        return r.bookmarked
    }
    func unbookmark(messageId: String) async throws -> Bool {
        let r: BookmarkedResponse = try await client.request(.delete("bookmarks", body: MessageIdBody(message_id: messageId.numericId)))
        return r.bookmarked
    }
}

/// Follow / unfollow (web `follow.ts`). `target` is a user id or username.
struct FollowAPI: Sendable {
    let client: APIClient

    func setFollowing(_ follow: Bool, target: String) async throws -> FollowingResponse {
        let body = TargetBody(target: target)
        if follow { return try await client.request(.post("follows", body: body)) }
        return try await client.request(.delete("follows", body: body))
    }

    func requests(cursor: String? = nil) async throws -> ArrayPage<Author> {
        let (items, meta): ([Author], APIMeta?) = try await client.requestWithMeta(
            .get("follow-requests", query: ["cursor": cursor, "limit": "30"]))
        return ArrayPage(items: items, nextCursor: meta?.cursor, hasMore: meta?.hasMore ?? false)
    }

    enum Action: String, Sendable {
        case approve = "follow-requests/approve"
        case decline = "follow-requests/decline"
        case remove = "followers/remove"
    }

    func review(_ action: Action, target: String) async throws {
        _ = try await client.send(.post(action.rawValue, body: TargetBody(target: target)))
    }

    private struct TargetBody: Encodable { let target: String }
}

/// Abuse reports (web `reports.ts`).
struct ReportsAPI: Sendable {
    let client: APIClient

    enum Target: String, Sendable { case message, user, story, post }

    @discardableResult
    func submit(targetType: Target, targetId: String, reason: String? = nil, note: String? = nil) async throws -> Bool {
        let r: ReportedResponse = try await client.request(.post("reports", body: Body(
            target_type: targetType.rawValue, target_id: targetId.numericId, reason: reason, note: note)))
        return r.reported
    }
    private struct Body: Encodable { let target_type: String; let target_id: Int; let reason: String?; let note: String? }
}
