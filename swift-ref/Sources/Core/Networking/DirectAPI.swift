import Foundation

/// What works the same in a direct chat and in a group.
protocol ChatRoutes: Sendable {
    var client: APIClient { get }
    /// `dms` or `groups`. The id of the other person or of the group follows it.
    var root: String { get }
}

extension ChatRoutes {
    /// One reaction per person. Nil takes it away.
    func react(_ emoji: String?, to message: String, in chat: String) async throws {
        try await client.send(.put("\(root)/\(chat)/messages/\(message)/reaction", body: ReactionBody(emoji: emoji)))
    }

    func edit(_ message: String, body: String, in chat: String) async throws {
        try await client.send(.patch("\(root)/\(chat)/messages/\(message)", body: ["body": body]))
    }

    /// Takes a message back for everybody.
    func unsend(_ message: String, in chat: String) async throws {
        try await client.send(.delete("\(root)/\(chat)/messages/\(message)"))
    }

    func setMuted(_ muted: Bool, chat: String) async throws {
        try await client.send(.put("\(root)/\(chat)/mute", body: ["muted": muted]))
    }

    /// The look of the chat, for everybody in it. Nil takes it away. 403 when the theme needs Plus.
    func setTheme(_ theme: ChatSkin?, chat: String) async throws {
        try await client.send(.put("\(root)/\(chat)/theme", body: ThemeBody(theme: theme?.rawValue)))
    }
}

private struct ThemeBody: Encodable {
    let theme: String?

    private enum CodingKeys: String, CodingKey { case theme }

    func encode(to encoder: Encoder) throws {
        // The server asks for an explicit null.
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(theme, forKey: .theme)
    }
}

private struct ReactionBody: Encodable {
    let emoji: String?

    private enum CodingKeys: String, CodingKey { case emoji }

    func encode(to encoder: Encoder) throws {
        // The server asks for an explicit null.
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(emoji, forKey: .emoji)
    }
}

/// Chats with one person. They are named by the user id of the other side.
struct DirectAPI: ChatRoutes {
    let client: APIClient
    let root = "dms"

    /// One row per person. `onlyGames` lists every message with a game instead.
    func list(cursor: String? = nil, onlyGames: Bool = false, limit: Int = 30) async throws -> Page<DirectChat> {
        try await client.page(Self.list(cursor, onlyGames: onlyGames, limit: limit))
    }

    func listSource(onlyGames: Bool = false) -> PageSource<DirectChat> {
        .pages(client) { Self.list($0, onlyGames: onlyGames) }
    }

    /// The games that players sent feedback about.
    func tags() async throws -> [MessageTagCount] {
        struct Tags: Decodable { let items: [MessageTagCount] }
        let tags: Tags = try await client.request(.get("dms/tags"))
        return tags.items
    }

    /// Every message about one of them, the newest first.
    func feedbackSource(game: String) -> PageSource<DirectChat> {
        .pages(client) { .get("dms", query: ["cursor": $0, "limit": "30", "filter": "feedback", "game": game]) }
    }

    /// The row of one shared game, for a push message about an invitation.
    func gameShare(messageId: String) async throws -> DirectChat? {
        let page: Page<DirectChat> = try await client.page(.get("dms", query: ["filter": "games", "message_id": messageId]))
        return page.items.first
    }

    /// Newest first. With `anchor` the page starts at that message and goes back in time, so
    /// newer messages are missing. 404 when the message is gone. Never a saved copy, because
    /// receipts and lost messages are decided by it.
    func thread(_ user: String, cursor: String? = nil, anchor: String? = nil, limit: Int = 30) async throws -> DirectThreadPage {
        try await client.fresh(Self.thread(user, cursor: cursor, anchor: anchor, limit: limit))
    }

    /// The chat as it was the last time, to show at once.
    func cachedThread(_ user: String) async -> DirectThreadPage? {
        await client.cached(Self.thread(user))
    }

    /// Gone for this person only. The other one keeps it, and a new message starts it again.
    func delete(_ user: String) async throws {
        try await client.send(.delete("dms/\(user)"))
    }

    func send(_ draft: DirectMessageDraft) async throws -> SentMessage {
        try await client.request(.post("dms", body: draft))
    }

    /// `through` is the newest message that was on screen. Without it everything counts as read.
    func markRead(_ user: String, through message: String? = nil) async throws {
        try await client.send(.post("dms/\(user)/read", query: ["through": message]))
    }

    /// Unread messages of the direct chats that are not muted. Groups are not in it: their
    /// rows carry their own numbers.
    func unreadCount() async throws -> Int {
        struct Answer: Decodable { let unread: Int }
        return try await client.request(.get("dms/unread/count"), as: Answer.self).unread
    }

    private static func list(_ cursor: String?, onlyGames: Bool, limit: Int = 30) -> Endpoint {
        .get("dms", query: ["cursor": cursor, "limit": String(limit), "filter": onlyGames ? "games" : nil], cache: cursor == nil)
    }

    private static func thread(_ user: String, cursor: String? = nil, anchor: String? = nil, limit: Int = 30) -> Endpoint {
        .get("dms/\(user)", query: ["cursor": cursor, "anchor": anchor, "limit": String(limit)],
             cache: cursor == nil && anchor == nil)
    }
}
