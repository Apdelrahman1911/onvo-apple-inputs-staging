import Foundation

/// A DM conversation summary (`models.ts`). `senderId == nil` on the last
/// message denotes a system/placeholder entry.
struct Conversation: Identifiable, Sendable, Equatable {
    let peer: Author
    let lastMessage: LastMessage
    var unread: Int

    var id: String { peer.id }

    struct LastMessage: Sendable, Equatable {
        let id: String
        let body: String?
        let createdAt: String
        let senderId: String?
    }
}

extension Conversation: Decodable {
    enum CodingKeys: String, CodingKey { case peer, lastMessage, unread }
    private struct WireLast: Decodable {
        let id: String; let body: String?; let createdAt: String; let senderId: String?; let recipientId: String?
        enum CodingKeys: String, CodingKey { case id, body, createdAt, senderId, recipientId }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeFlexibleID(forKey: .id)
            body = try c.decodeIfPresent(String.self, forKey: .body)
            createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
            senderId = try c.decodeFlexibleIDIfPresent(forKey: .senderId)
            recipientId = try c.decodeFlexibleIDIfPresent(forKey: .recipientId)
        }
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        peer = try c.decode(Author.self, forKey: .peer)
        let w = try c.decode(WireLast.self, forKey: .lastMessage)
        lastMessage = LastMessage(id: w.id, body: w.body, createdAt: w.createdAt, senderId: w.senderId)
        unread = try c.decodeIfPresent(Int.self, forKey: .unread) ?? 0
    }
}

/// DMs carry sender_id directly. They have no public message author or thread.
struct DirectMessage: Identifiable, Decodable, Sendable {
    let id: String
    let senderId: String
    let body: String?

    enum CodingKeys: String, CodingKey { case id, senderId, body }

    init(id: String, senderId: String, body: String?) {
        self.id = id
        self.senderId = senderId
        self.body = body
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        senderId = try c.decodeFlexibleID(forKey: .senderId)
        body = try c.decodeIfPresent(String.self, forKey: .body)
    }
}

struct SendDirectMessage: Encodable, Sendable {
    let recipient_id: Int
    let body: String
}

struct UnreadDirectMessages: Decodable, Sendable { let unread: Int }
