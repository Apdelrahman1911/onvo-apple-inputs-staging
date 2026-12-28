import Foundation

/// Profiles, lists of people, and blocking.
struct UsersAPI: Sendable {
    let client: APIClient

    /// Takes a user id or a username.
    func profile(idOrUsername: String) async throws -> Profile {
        try await client.request(.get("users/\(idOrUsername)", cache: true))
    }

    /// Needs two characters.
    func search(_ q: String, limit: Int = 20) async throws -> [Author] {
        try await client.array(.get("users/search", query: ["q": q, "limit": String(limit)])).items
    }

    /// People to follow. `similarTo` is the id of a profile that the others should resemble.
    func suggested(limit: Int = 10, similarTo user: String? = nil) async throws -> [Author] {
        try await client.array(.get("users/suggested", query: ["limit": String(min(limit, 30)), "similar_to": user])).items
    }

    func followers(userId: String, cursor: String? = nil, limit: Int = 30) async throws -> ArrayPage<Author> {
        try await follows("followers", userId: userId, cursor: cursor, limit: limit)
    }

    func following(userId: String, cursor: String? = nil, limit: Int = 30) async throws -> ArrayPage<Author> {
        try await follows("following", userId: userId, cursor: cursor, limit: limit)
    }

    /// The people who belong to a business.
    func affiliates(of business: String, cursor: String? = nil, limit: Int = 30) async throws -> ArrayPage<Author> {
        try await client.array(.get("users/\(business)/affiliates", query: ["cursor": cursor, "limit": String(limit)]))
    }

    func affiliatesSource(of business: String) -> PageSource<Author> { .arrays { try await affiliates(of: business, cursor: $0) } }
    func followersSource(userId: String) -> PageSource<Author> { .arrays { try await followers(userId: userId, cursor: $0) } }
    func followingSource(userId: String) -> PageSource<Author> { .arrays { try await following(userId: userId, cursor: $0) } }

    // MARK: Blocking. The API calls it mute.

    /// Neither side can write to the other or see its posts.
    func setBlocked(_ blocked: Bool, userId: String) async throws {
        struct Body: Encodable { let target_user_id: Int; let action: String }
        try await client.send(.post("mutes", body: Body(target_user_id: try userId.wireID(), action: Self.action(blocked))))
    }

    /// Blocks the anonymous sender behind a question.
    func setBlocked(_ blocked: Bool, vuse: String) async throws {
        struct Body: Encodable { let target_vuse: String; let action: String }
        try await client.send(.post("mutes", body: Body(target_vuse: vuse, action: Self.action(blocked))))
    }

    private static func action(_ blocked: Bool) -> String { blocked ? "mute" : "unmute" }

    private func follows(_ type: String, userId: String, cursor: String?, limit: Int) async throws -> ArrayPage<Author> {
        try await client.array(.get("users/follows/\(type)",
                                    query: ["user_id": userId, "cursor": cursor, "limit": String(limit)]))
    }
}
