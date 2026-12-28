import Foundation

/// A person who saw or liked the viewer's own story.
struct StoryViewer: Identifiable, Sendable, Equatable {
    /// Nil for a guest.
    var user: Author?
    let liked: Bool
    /// When it was seen, or liked in the list of likes.
    let viewedAt: String

    var id: String { user?.id ?? "guest-\(viewedAt)" }
}

extension StoryViewer: Decodable {
    private enum CodingKeys: String, CodingKey { case id, viewedAt, likedAt, liked }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        user = c.readID(.id) == nil ? nil : try Author(from: decoder)
        let likedAt: String? = c.read(.likedAt)
        viewedAt = c.read(.viewedAt) ?? likedAt ?? ""
        liked = likedAt != nil || c.read(.liked, or: false)
    }
}

/// A comment below a story, with its answers.
struct StoryComment: Codable, Sendable, Identifiable, Equatable {
    static let maxLength = 1000

    let id: String
    /// The guest without an id when the comment is anonymous.
    let author: Author
    let body: String
    let createdAt: String
    var likes: Int
    var liked: Bool
    var replies: [StoryComment]
    let isAnonymous: Bool
}

extension StoryComment {
    private enum CodingKeys: String, CodingKey { case id, author, body, createdAt, likes, liked, replies, isAnonymous }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        author = try c.decode(Author.self, forKey: .author)
        body = c.read(.body, or: "")
        createdAt = c.read(.createdAt, or: "")
        likes = c.read(.likes, or: 0)
        liked = c.read(.liked, or: false)
        replies = c.readList(.replies)
        isAnonymous = c.read(.isAnonymous, or: false)
    }
}
