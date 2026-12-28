import Foundation

/// What a person does with a post in one tap. Every call can be repeated safely.
struct EngageAPI: Sendable {
    let client: APIClient

    func setLiked(_ liked: Bool, messageId: String) async throws -> Bool {
        let body = try MessageIdBody(messageId)
        let answer: LikedResponse = try await client.request(liked ? .post("likes", body: body) : .delete("likes", body: body))
        return answer.liked
    }

    func setBookmarked(_ bookmarked: Bool, messageId: String) async throws -> Bool {
        let body = try MessageIdBody(messageId)
        let answer: BookmarkedResponse = try await client.request(
            bookmarked ? .post("bookmarks", body: body) : .delete("bookmarks", body: body))
        return answer.bookmarked
    }

    func setReposted(_ reposted: Bool, messageId: String) async throws {
        if reposted {
            try await client.send(.post("messages/repost", body: try MessageIdBody(messageId)))
        } else {
            try await client.send(.delete("messages/\(messageId)/reposts"))
        }
    }

    /// Without text this is a plain repost. `photo` is the file id of an upload of the kind
    /// `MessageDraft.photoKind` and needs a text beside it. The server takes no game and no film
    /// in a quote.
    func quote(messageId: String, body: String?, photo: String? = nil) async throws -> RepostResponse {
        let hasText = body?.contains { !$0.isWhitespace } ?? false
        guard photo == nil || hasText else {
            // The server would repost and drop the photo without a word.
            throw APIError(httpStatus: 0, rawCode: "invalid_request", message: "A photo in a quote needs a text")
        }
        return try await client.request(.post("messages/repost", body: MessageDraft(
            message_id: try messageId.wireID(), body: body, attachment: photo.map(PostAttachment.photo))))
    }
}
