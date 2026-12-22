import Foundation

/// Profiles, search, suggestions, mutes, and follower/following lists
/// (web `users.ts`). Follower lists are bare arrays with the cursor in `meta`.
struct UsersAPI: Sendable {
    let client: APIClient

    func profile(idOrUsername: String) async throws -> Profile {
        let id = idOrUsername.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? idOrUsername
        return try await client.request(.get("users/\(id)", auth: .anonOrUser))
    }

    func search(_ q: String, limit: Int = 20) async throws -> [Author] {
        try await client.request(.get("users/search", query: ["q": q, "limit": String(limit)], auth: .anonOrUser))
    }

    func suggested(limit: Int = 10) async throws -> [Author] {
        try await client.request(.get("users/suggested", query: ["limit": String(limit)]))
    }

    func mute(userId: String) async throws {
        _ = try await client.send(.post("mutes", body: MuteUserBody(target_user_id: userId.numericId, action: "mute")))
    }
    func unmute(userId: String) async throws {
        _ = try await client.send(.post("mutes", body: MuteUserBody(target_user_id: userId.numericId, action: "unmute")))
    }
    /// Block an anonymous guest by `vuse` alias.
    func muteVuse(_ vuse: String) async throws {
        _ = try await client.send(.post("mutes", body: MuteVuseBody(target_vuse: vuse, action: "mute")))
    }
    /// Unblock a previously-blocked anonymous guest.
    func unmuteVuse(_ vuse: String) async throws {
        _ = try await client.send(.post("mutes", body: MuteVuseBody(target_vuse: vuse, action: "unmute")))
    }

    /// Followers/following — returns the page plus the cursor from `meta`.
    func followers(userId: String, cursor: String? = nil, limit: Int = 30) async throws -> ArrayPage<Author> {
        try await follows("followers", userId: userId, cursor: cursor, limit: limit)
    }
    func following(userId: String, cursor: String? = nil, limit: Int = 30) async throws -> ArrayPage<Author> {
        try await follows("following", userId: userId, cursor: cursor, limit: limit)
    }

    private func follows(_ type: String, userId: String, cursor: String?, limit: Int) async throws -> ArrayPage<Author> {
        let (items, meta): ([Author], APIMeta?) = try await client.requestWithMeta(.get("users/follows/\(type)",
            query: ["user_id": userId, "cursor": cursor, "limit": String(limit)]))
        return ArrayPage(items: items, nextCursor: meta?.cursor, hasMore: meta?.hasMore ?? false)
    }

    private struct MuteUserBody: Encodable { let target_user_id: Int; let action: String }
    private struct MuteVuseBody: Encodable { let target_vuse: String; let action: String }
}
