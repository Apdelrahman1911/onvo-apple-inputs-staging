import Foundation

/// Questions between two people: anonymous or signed, private until they are answered.
struct QuestionsAPI: Sendable {
    let client: APIClient

    // MARK: Reading

    /// Questions that wait for an answer. `archived` shows the ones put away instead.
    func inbox(cursor: String? = nil, archived: Bool = false, mediaType: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.page(Self.inbox(cursor, archived: archived, mediaType: mediaType, limit: limit))
    }

    func inboxSource(archived: Bool = false) -> PageSource<Message> { .pages(client) { Self.inbox($0, archived: archived) } }

    /// Questions the viewer asked. The author of a row is the person who was asked.
    func sent(cursor: String? = nil, limit: Int = 20) async throws -> Page<Message> {
        try await client.page(Self.sent(cursor, limit: limit))
    }

    func sentSource() -> PageSource<Message> { .pages(client) { Self.sent($0) } }

    /// Nil when it was deleted, answered or never sent to the viewer.
    func question(id: String) async throws -> Message? {
        let page: Page<Message> = try await client.page(.get("posts/inbox", query: ["message_id": id]))
        return page.items.first { $0.id == id }
    }

    /// Roughly where the question was sent from. Needs ONVO Plus, 403 otherwise.
    func senderLocation(messageId: String) async throws -> SenderLocation {
        try await client.request(.get("messages/\(messageId)/sender-location"))
    }

    // MARK: Writing

    /// Works for guests too. An id of "0" means the server dropped the question, because the
    /// other side blocked the sender: show it as sent.
    func ask(_ draft: QuestionDraft) async throws -> SentMessage {
        try await client.request(.post("messages", body: draft, auth: .anonOrUser))
    }

    /// Publishes the question with its answer. The text is required.
    func answer(_ draft: MessageDraft) async throws -> AnswerResponse {
        try await client.request(.post("messages/reply", body: draft))
    }

    func markSeen(_ ids: [String]) async throws { try await change("messages/seen", ids) }
    func archive(_ ids: [String]) async throws { try await change("messages/archive", ids) }
    func unarchive(_ ids: [String]) async throws { try await change("messages/unarchive", ids) }

    /// The server deletes questions, answers, posts and replies in the same way.
    func delete(_ ids: [String]) async throws {
        for batch in ids.batches(of: Self.maxIds) {
            try await client.send(.delete("messages", body: IdsBody(batch)))
        }
    }

    /// Takes a question back before it is answered. Needs ONVO Plus.
    func unsend(messageId: String) async throws {
        try await client.send(.post("messages/\(messageId)/unsend"))
    }

    /// Blocks the sender of a question. For an anonymous one, `vuse` of the question stands for
    /// the person, who stays unknown.
    func setBlocked(_ blocked: Bool, sender: QuestionSender) async throws {
        let users = UsersAPI(client: client)
        switch sender {
        case .anonymous(let vuse): try await users.setBlocked(blocked, vuse: vuse)
        case .user(let id): try await users.setBlocked(blocked, userId: id)
        }
    }

    // MARK: Requests

    private static let maxIds = 200

    private func change(_ path: String, _ ids: [String]) async throws {
        for batch in ids.batches(of: Self.maxIds) {
            try await client.send(.post(path, body: IdsBody(batch)))
        }
    }

    private static func inbox(_ cursor: String?, archived: Bool, mediaType: String? = nil, limit: Int = 20) -> Endpoint {
        .get("posts/inbox", query: ["cursor": cursor, "limit": String(limit), "media_type": mediaType,
                                    "archived": archived ? "1" : nil], cache: true)
    }

    private static func sent(_ cursor: String?, limit: Int = 20) -> Endpoint {
        .get("posts/sent", query: ["cursor": cursor, "limit": String(limit)], cache: true)
    }
}

/// Who a block of a question is about.
enum QuestionSender: Sendable, Hashable {
    case anonymous(vuse: String)
    case user(id: String)
}
