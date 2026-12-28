import Foundation

/// Following people, and the requests a private account receives.
struct FollowsAPI: Sendable {
    let client: APIClient

    /// `target` is a user id or a username. A private account answers with a request, and
    /// unfollowing takes a request back.
    func setFollowing(_ follow: Bool, target: String) async throws -> FollowingResponse {
        struct Body: Encodable { let target: String }
        let body = Body(target: target)
        return try await client.request(follow ? .post("follows", body: body) : .delete("follows", body: body))
    }

    /// People who ask to follow the viewer.
    func requests(cursor: String? = nil) async throws -> ArrayPage<Author> {
        try await client.array(.get("follow-requests", query: ["cursor": cursor, "limit": "30"]))
    }

    func requestsSource() -> PageSource<Author> { .arrays { try await requests(cursor: $0) } }

    enum Action: String, Sendable {
        case approve = "follow-requests/approve"
        case decline = "follow-requests/decline"
        /// Takes away somebody who follows already.
        case remove = "followers/remove"
    }

    /// `target` must be a user id. The server refuses usernames here.
    func review(_ action: Action, target: String) async throws {
        struct Body: Encodable { let target: Int }
        try await client.send(.post(action.rawValue, body: Body(target: try target.wireID())))
    }
}
