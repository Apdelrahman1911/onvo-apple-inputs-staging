import Foundation

/// Names a chat everywhere: routes, stores, saved copies and the outbox. Direct chats use
/// the user id of the other person, groups their own id.
enum ChatID: Hashable, Codable, Sendable {
    case direct(String)
    case group(String)
}

/// A row of `GET dms`. The games filter lists messages, so one person can fill several rows.
struct DirectChat: Hashable, Sendable, Identifiable {
    struct RowID: Hashable, Sendable { let peer: String; let message: String }

    let peer: Author
    var lastMessage: ChatMessage
    var unread: Int
    var muted: Bool

    var id: RowID { RowID(peer: peer.id, message: lastMessage.id) }
    var chat: ChatID { .direct(peer.id) }
}

/// A row of `GET groups`.
struct GroupChat: Hashable, Sendable, Identifiable {
    struct RowID: Hashable, Sendable { let group: String; let message: String? }

    let groupId: String
    let name: String
    var muted: Bool
    var unread: Int
    /// Members, the viewer included.
    let count: Int
    let avatarUrls: [String]
    /// An unread message that names the viewer.
    let mentionId: String?
    /// The name of the person who wrote last.
    let sender: String?
    let updatedAt: Date?
    var lastMessage: ChatMessage?

    var id: RowID { RowID(group: groupId, message: lastMessage?.id) }
    var chat: ChatID { .group(groupId) }
}

extension DirectChat: Decodable {
    private enum CodingKeys: String, CodingKey { case peer, lastMessage, unread, muted }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        peer = try c.decode(Author.self, forKey: .peer)
        lastMessage = try c.decode(ChatMessage.self, forKey: .lastMessage)
        unread = c.read(.unread, or: 0)
        muted = c.read(.muted, or: false)
    }
}

extension GroupChat: Decodable {
    private enum CodingKeys: String, CodingKey {
        case groupId = "id", name, muted, unread, count, avatarUrls, mentionId, sender, updatedAt, lastMessage
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        groupId = try c.decodeFlexibleID(forKey: .groupId)
        name = c.read(.name, or: "")
        muted = c.read(.muted, or: false)
        unread = c.read(.unread, or: 0)
        count = c.read(.count, or: 0)
        avatarUrls = c.readList(.avatarUrls)
        mentionId = c.readID(.mentionId)
        sender = c.readText(.sender)
        updatedAt = c.readDate(.updatedAt)
        lastMessage = c.read(.lastMessage)
    }
}
