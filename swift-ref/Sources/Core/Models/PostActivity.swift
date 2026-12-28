import Foundation

/// A person who liked a post.
struct Liker: Decodable, Sendable, Identifiable, Equatable {
    var user: Author
    let likedAt: String?

    var id: String { user.id }

    private enum CodingKeys: String, CodingKey { case likedAt }

    init(from decoder: Decoder) throws {
        user = try Author(from: decoder)
        likedAt = try decoder.container(keyedBy: CodingKeys.self).read(.likedAt)
    }
}

/// A person who reposted or quoted a post.
struct Reposter: Decodable, Sendable, Identifiable, Equatable {
    struct Quote: Decodable, Sendable, Equatable {
        let id: String
        let body: String?
    }

    var user: Author
    let repostedAt: String?
    let quote: Quote?

    /// One person can appear for a repost and again for every quote.
    var id: String { quote.map { "quote-\($0.id)" } ?? "repost-\(user.id)" }

    private enum CodingKeys: String, CodingKey { case repostedAt, quote }

    init(from decoder: Decoder) throws {
        user = try Author(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        repostedAt = c.read(.repostedAt)
        quote = c.read(.quote)
    }
}

extension Reposter.Quote {
    private enum CodingKeys: String, CodingKey { case id, body }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        body = c.read(.body)
    }
}
