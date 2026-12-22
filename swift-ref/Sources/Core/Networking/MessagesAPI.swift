import Foundation

/// Inbox message actions: send/answer/repost/edit/seen/archive/unsend, plus the
/// onvo Plus sender-location lookup (web `messages.ts`). `send` is anon-allowed.
struct MessagesAPI: Sendable {
    let client: APIClient

    /// Send an inbound message into a user's inbox (anonymous by default).
    /// Prefer `mediaUploadId` over `mediaUrl` — the API resolves it against
    /// Oblien for namespace + kind validation. Anonymous sends CAN'T use
    /// `mediaUploadId` (no user id to scope by), so anon paths still go via
    /// the URL — the API validates it's on our own CDN host.
    func send(recipient: String, body: String?, isAnonymous: Bool = true,
              mediaType: String? = nil, mediaUrl: String? = nil, mediaUploadId: String? = nil) async throws -> String {
        let r: IdResponse = try await client.request(.post("messages", body: SendBody(
            recipient: recipient, body: body, is_anonymous: isAnonymous,
            media_type: mediaType, media_url: mediaUrl, media_upload_id: mediaUploadId), auth: .anonOrUser))
        return r.id
    }

    /// Answer an inbox question — publishes a post.
    func reply(messageId: String, body: String, mediaType: String? = nil,
               mediaUrl: String? = nil, mediaUploadId: String? = nil, media: MediaReference? = nil) async throws -> AnswerResponse {
        try await client.request(.post("messages/reply", body: ReplyBody(
            message_id: messageId.numericId, body: body,
            media_type: mediaType, media_url: mediaUrl, media_upload_id: mediaUploadId, media: media)))
    }

    func repost(messageId: String, body: String? = nil, mediaType: String? = nil,
                mediaUrl: String? = nil, mediaUploadId: String? = nil) async throws -> RepostResponse {
        try await client.request(.post("messages/repost", body: RepostBody(
            message_id: messageId.numericId, body: body,
            media_type: mediaType, media_url: mediaUrl, media_upload_id: mediaUploadId)))
    }

    func unrepost(messageId: String) async throws {
        _ = try await client.send(.delete("messages/\(messageId)/reposts"))
    }

    /// Edit a message you authored (reply / published answer / quote).
    func edit(messageId: String, body: String? = nil, mediaType: String? = nil,
              mediaUrl: String? = nil, mediaUploadId: String? = nil) async throws -> String {
        let r: IdResponse = try await client.request(.patch("messages/\(messageId)", body: EditBody(
            body: body, media_type: mediaType, media_url: mediaUrl, media_upload_id: mediaUploadId)))
        return r.id
    }

    func seen(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        _ = try await client.send(.post("messages/seen", body: IdsBody(ids: ids.map(\.numericId))))
    }
    func archive(ids: [String]) async throws {
        _ = try await client.send(.post("messages/archive", body: IdsBody(ids: ids.map(\.numericId))))
    }
    func unarchive(ids: [String]) async throws {
        _ = try await client.send(.post("messages/unarchive", body: IdsBody(ids: ids.map(\.numericId))))
    }
    func remove(ids: [String]) async throws {
        _ = try await client.send(.delete("messages", body: IdsBody(ids: ids.map(\.numericId))))
    }

    /// onvo Plus: retract a sent question while still unanswered.
    func unsend(messageId: String) async throws {
        _ = try await client.send(.post("messages/\(messageId)/unsend"))
    }

    /// onvo Plus: resolve the anonymous sender's approximate location.
    func senderLocation(messageId: String) async throws -> SenderLocation {
        try await client.request(.get("messages/\(messageId)/sender-location"))
    }

    private struct SendBody: Encodable {
        let recipient: String; let body: String?; let is_anonymous: Bool
        let media_type: String?; let media_url: String?; let media_upload_id: String?
    }
    private struct ReplyBody: Encodable {
        let message_id: Int; let body: String
        let media_type: String?; let media_url: String?; let media_upload_id: String?
        let media: MediaReference?
    }
    private struct RepostBody: Encodable {
        let message_id: Int; let body: String?
        let media_type: String?; let media_url: String?; let media_upload_id: String?
    }
    private struct EditBody: Encodable {
        let body: String?; let media_type: String?; let media_url: String?; let media_upload_id: String?
    }
}
