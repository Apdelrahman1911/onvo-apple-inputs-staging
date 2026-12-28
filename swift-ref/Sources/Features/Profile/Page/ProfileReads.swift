import Foundation

/// What a profile reads. These routes are open to guests, and for a guest they must go out
/// without the token for anonymous questions: the server answers that one with an error.
/// `.user` sends the member's token, or none. The answers are kept for offline.
struct ProfileReads: Sendable {
    let client: APIClient

    /// Says whether it is the one of last time: that one must not overrule what was tapped since.
    func profile(_ handle: String) async throws -> Reading<Profile> { try await client.reading(Self.profile(handle)) }

    func savedProfile(_ handle: String) async -> Profile? { await client.cached(Self.profile(handle), as: Profile.self) }

    /// Posts, public answers, reposts and named comments, newest activity first.
    func posts(_ user: String) -> PageSource<Message> {
        .pages(client) { Self.posts(user, $0) }
    }

    func saved() -> PageSource<Message> {
        .pages(client) { .get("posts/bookmarks", query: ["cursor": $0, "limit": "20"], cache: $0 == nil) }
    }

    /// Asks again for what this person no longer may see. The empty answers replace the saved
    /// ones, so nothing is left on the device.
    func replaceSavedContent(of user: String) async {
        _ = try? await client.request(Self.posts(user, nil), as: Page<AnyCodable>.self)
    }

    private static func profile(_ handle: String) -> Endpoint { .get("users/\(handle)", cache: true) }

    private static func posts(_ user: String, _ cursor: String?) -> Endpoint {
        .get("users/\(user)/posts", query: ["cursor": cursor, "limit": "20", "include_replies": "1"], cache: cursor == nil)
    }
}
