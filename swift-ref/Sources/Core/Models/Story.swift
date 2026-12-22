import Foundation

/// A 9:16 story (`models.ts`). `viewers`/`comments` are fetched separately and
/// start empty.
struct Story: Identifiable, Sendable, Equatable {
    let id: String
    let user: Author
    let imageUrl: String
    let caption: String?
    let createdAt: String
    var seen: Bool
    var likes: Int
    var liked: Bool
    var views: Int
    var viewers: [StoryViewer]
    var comments: [StoryComment]
}

/// `user == nil` denotes an anonymous "ONVO Guest" view.
struct StoryViewer: Identifiable, Sendable, Equatable {
    let user: Author?
    var liked: Bool
    let viewedAt: String
    var id: String { user?.id ?? "guest-\(viewedAt)" }
}

/// Recursive story comment (`models.ts`); shape matches the API DTO directly.
struct StoryComment: Codable, Sendable, Identifiable, Equatable {
    let id: String
    let author: Author
    let body: String
    let createdAt: String
    var likes: Int
    var liked: Bool
    var replies: [StoryComment]
    /// Anonymous comment — the server returns a blank "ONVO Guest" author, so the
    /// client renders the guest mask instead of the (empty) author avatar.
    let isAnonymous: Bool

    enum CodingKeys: String, CodingKey { case id, author, body, createdAt, likes, liked, replies, isAnonymous }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        author = try c.decode(Author.self, forKey: .author)
        body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        likes = try c.decodeIfPresent(Int.self, forKey: .likes) ?? 0
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked) ?? false
        replies = try c.decodeIfPresent([StoryComment].self, forKey: .replies) ?? []
        isAnonymous = try c.decodeIfPresent(Bool.self, forKey: .isAnonymous) ?? false
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(author, forKey: .author)
        try c.encode(body, forKey: .body); try c.encode(createdAt, forKey: .createdAt)
        try c.encode(likes, forKey: .likes); try c.encode(liked, forKey: .liked)
        try c.encode(replies, forKey: .replies); try c.encode(isAnonymous, forKey: .isAnonymous)
    }
}

// MARK: - Wire DTOs + adapters (port of adapters.ts)

/// Flat story DTO from `GET stories` (`adapters.ts` ApiStory).
struct ApiStory: Decodable, Sendable {
    let id: String
    let userId: String
    let username: String?
    let displayName: String?
    let avatarUrl: String?
    let avatarUrlLarge: String?
    let imageUrl: String?
    let caption: String?
    let createdAt: String
    let likesCount: Int?
    let viewersCount: Int?
    let liked: Bool?
    let seen: Bool?

    enum CodingKeys: String, CodingKey {
        case id, userId, username, displayName, avatarUrl, avatarUrlLarge, imageUrl, caption, createdAt
        case likesCount, viewersCount, liked, seen
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        userId = try c.decodeFlexibleID(forKey: .userId)
        username = try c.decodeIfPresent(String.self, forKey: .username)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
        avatarUrlLarge = try c.decodeIfPresent(String.self, forKey: .avatarUrlLarge)
        imageUrl = try c.decodeIfPresent(String.self, forKey: .imageUrl)
        caption = try c.decodeIfPresent(String.self, forKey: .caption)
        createdAt = try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        likesCount = try c.decodeIfPresent(Int.self, forKey: .likesCount)
        viewersCount = try c.decodeIfPresent(Int.self, forKey: .viewersCount)
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked)
        seen = try c.decodeIfPresent(Bool.self, forKey: .seen)
    }

    func toStory() -> Story {
        Story(
            id: id,
            user: Author(id: userId, username: username ?? "", displayName: displayName,
                         avatarUrl: avatarUrl, avatarUrlLarge: avatarUrlLarge),
            imageUrl: imageUrl ?? "",
            caption: caption,
            createdAt: createdAt,
            seen: seen ?? false,
            likes: likesCount ?? 0,
            liked: liked ?? false,
            views: viewersCount ?? 0,
            viewers: [],
            comments: []
        )
    }
}

/// Flat viewer DTO from `GET stories/viewers`.
struct StoryViewerDTO: Decodable, Sendable {
    let id: String?
    let username: String?
    let displayName: String?
    let avatarUrl: String?
    let avatarUrlLarge: String?
    let viewedAt: String
    let liked: Bool
    enum CodingKeys: String, CodingKey { case id, username, displayName, avatarUrl, avatarUrlLarge, viewedAt, liked }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleIDIfPresent(forKey: .id)
        username = try c.decodeIfPresent(String.self, forKey: .username)
        displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        avatarUrl = try c.decodeIfPresent(String.self, forKey: .avatarUrl)
        avatarUrlLarge = try c.decodeIfPresent(String.self, forKey: .avatarUrlLarge)
        viewedAt = try c.decodeIfPresent(String.self, forKey: .viewedAt) ?? ""
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked) ?? false
    }
    func toViewer() -> StoryViewer {
        let user = id.map { Author(id: $0, username: username ?? "", displayName: displayName,
                                   avatarUrl: avatarUrl, avatarUrlLarge: avatarUrlLarge) }
        return StoryViewer(user: user, liked: liked, viewedAt: viewedAt)
    }
}
