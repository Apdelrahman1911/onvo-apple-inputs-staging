import Foundation

extension Message {
    struct Counts: Codable, Sendable, Equatable {
        var likes = 0
        var reposts = 0
        var replies = 0
        var bookmarks = 0
    }

    /// What the viewer did with the message.
    struct Viewer: Codable, Sendable, Equatable {
        var liked = false
        var bookmarked = false
        var reposted = false
    }

    /// The question a published answer belongs to. The server fills `author` for anonymous
    /// questions too, with the guest.
    struct Question: Codable, Sendable, Equatable {
        let id: String
        let body: String?
        let createdAt: String
        let senderVuse: String?
        let isAnonymous: Bool
        let author: Author?
        let mediaType: String?
        let mediaUrl: String?
        let attachment: PostMedia?

        /// The attachment as `MediaEmbed` takes it.
        var media: AnyCodable? { attachment?.legacy }
    }

    struct Quote: Codable, Sendable, Equatable {
        let id: String
        /// Nil when the quoted post is gone or closed to the viewer.
        let postId: String?
        let body: String?
        let isAnonymous: Bool
        let author: Author?
    }

    struct ReplyTo: Codable, Sendable, Equatable {
        let id: String
        let username: String?
        let body: String?
    }
}

extension Message.Counts {
    private enum CodingKeys: String, CodingKey { case likes, reposts, replies, bookmarks }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        likes = c.read(.likes, or: 0)
        reposts = c.read(.reposts, or: 0)
        replies = c.read(.replies, or: 0)
        bookmarks = c.read(.bookmarks, or: 0)
    }
}

extension Message.Viewer {
    private enum CodingKeys: String, CodingKey { case liked, bookmarked, reposted }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        liked = c.read(.liked, or: false)
        bookmarked = c.read(.bookmarked, or: false)
        reposted = c.read(.reposted, or: false)
    }
}

extension Message.Question {
    private enum CodingKeys: String, CodingKey {
        case id, body, createdAt, senderVuse, isAnonymous, author, mediaType, mediaUrl, attachment = "media"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        body = c.read(.body)
        createdAt = c.read(.createdAt, or: "")
        senderVuse = c.read(.senderVuse)
        // Never name a sender the server did not clearly name.
        isAnonymous = c.read(.isAnonymous, or: true)
        author = c.read(.author)
        mediaType = c.read(.mediaType)
        mediaUrl = c.read(.mediaUrl)
        attachment = c.read(.attachment)
    }
}

extension Message.Quote {
    private enum CodingKeys: String, CodingKey { case id, postId, body, isAnonymous, author }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        postId = c.readID(.postId)
        body = c.read(.body)
        isAnonymous = c.read(.isAnonymous, or: false)
        author = c.read(.author)
    }
}

extension Message.ReplyTo {
    private enum CodingKeys: String, CodingKey { case id, username, body }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        username = c.read(.username)
        body = c.read(.body)
    }
}
