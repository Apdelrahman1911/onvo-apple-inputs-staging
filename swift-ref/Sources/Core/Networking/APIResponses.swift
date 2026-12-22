import Foundation

// Small response payloads shared across domain APIs. Decoded with
// `convertFromSnakeCase` (so `blocked_words` → `blockedWords`, etc.).

struct LikedResponse: Decodable, Sendable { let liked: Bool }
struct BookmarkedResponse: Decodable, Sendable { let bookmarked: Bool }
struct FollowingResponse: Decodable, Sendable {
    let following: Bool
    let requested: Bool?
}
struct CountResponse: Decodable, Sendable { let count: Int }
struct AvailableResponse: Decodable, Sendable { let available: Bool }
struct ReportedResponse: Decodable, Sendable { let reported: Bool }

/// Stripe billing portal link for existing web subscriptions.
struct LinkResponse: Decodable, Sendable { let url: String }

/// `{ blocked_words }`.
struct BlockedWordsResponse: Decodable, Sendable { let blockedWords: [String] }

/// `{ id }` where id may be numeric or string.
struct IdResponse: Decodable, Sendable {
    let id: String
    enum CodingKeys: String, CodingKey { case id }
    init(from decoder: Decoder) throws {
        id = try decoder.container(keyedBy: CodingKeys.self).decodeFlexibleID(forKey: .id)
    }
}

/// `{ post_id, message_id }` — author-originated post.
struct OriginateResponse: Decodable, Sendable {
    let postId: String
    let messageId: String
    enum CodingKeys: String, CodingKey { case postId, messageId }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        postId = try c.decodeFlexibleID(forKey: .postId)
        messageId = try c.decodeFlexibleID(forKey: .messageId)
    }
}

/// `{ post_id, reply_id }` — answering an inbox question publishes a post.
struct AnswerResponse: Decodable, Sendable {
    let postId: String
    let replyId: String
    enum CodingKeys: String, CodingKey { case postId, replyId }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        postId = try c.decodeFlexibleID(forKey: .postId)
        replyId = try c.decodeFlexibleID(forKey: .replyId)
    }
}

/// `{ kind: 'quote'|'repost', id?, message_id?, post_id? }`.
struct RepostResponse: Decodable, Sendable {
    let kind: String
    let id: String?
    let messageId: String?
    let postId: String?
    enum CodingKeys: String, CodingKey { case kind, id, messageId, postId }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decodeIfPresent(String.self, forKey: .kind) ?? "repost"
        id = try c.decodeFlexibleIDIfPresent(forKey: .id)
        messageId = try c.decodeFlexibleIDIfPresent(forKey: .messageId)
        postId = try c.decodeFlexibleIDIfPresent(forKey: .postId)
    }
}

/// `PUT settings/og` → `{ ok, og }`.
struct OgResponse: Decodable, Sendable { let ok: Bool; let og: OgPrefs? }

// Common numeric-id request bodies (wire-exact snake field names).
struct MessageIdBody: Encodable { let message_id: Int }
struct IdsBody: Encodable { let ids: [Int] }

extension String {
    /// Coerce a string id to the numeric form the API expects in request bodies.
    var numericId: Int { Int(self) ?? 0 }
}
