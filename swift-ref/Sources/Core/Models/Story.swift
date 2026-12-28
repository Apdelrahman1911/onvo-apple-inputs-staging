import Foundation

/// A 9:16 story: a picture, or a shared game.
struct Story: Identifiable, Sendable, Equatable {
    let id: String
    let user: Author
    /// Never use this without `hasPicture`: the server puts the guest avatar here when a
    /// story has no picture. Empty when there is none at all.
    let imageUrl: String
    /// The game, invitation or room this story shares.
    let game: GameRef?
    var caption: String?
    let createdAt: String
    let expiresAt: Date?
    var seen: Bool
    var likes: Int
    var liked: Bool
    /// How many people saw it. The server sends it to everybody, the app shows it to the author.
    var views: Int

    /// `guestAvatar` is `guestAvatarUrl` of the status response.
    func hasPicture(guestAvatar: String?) -> Bool {
        !imageUrl.isEmpty && imageUrl != guestAvatar
    }

    func hasEnded(at now: Date = Date()) -> Bool {
        expiresAt.map { $0 <= now } ?? false
    }
}

extension Story: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, userId, username, displayName, avatarUrl, avatarUrlLarge
        case imageUrl, media, caption, likesCount, viewersCount, liked, seen, createdAt, expiresAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        user = Author(id: try c.decodeFlexibleID(forKey: .userId), username: c.read(.username, or: ""),
                      displayName: c.read(.displayName), avatarUrl: c.read(.avatarUrl),
                      avatarUrlLarge: c.read(.avatarUrlLarge), marks: try AccountMarks(from: decoder))
        imageUrl = c.read(.imageUrl, or: "")
        game = c.read(.media)
        caption = c.readText(.caption)
        createdAt = c.read(.createdAt, or: "")
        expiresAt = c.readDate(.expiresAt)
        seen = c.read(.seen, or: false)
        likes = c.read(.likesCount, or: 0)
        liked = c.read(.liked, or: false)
        views = c.read(.viewersCount, or: 0)
    }
}

/// One story, and from newer servers all that run of the same person, the oldest first.
struct StorySeries: Decodable, Sendable {
    let story: Story
    /// Empty when the server does not send it, or when the story itself has ended.
    let series: [Story]

    private enum CodingKeys: String, CodingKey { case series }

    init(from decoder: Decoder) throws {
        story = try Story(from: decoder)
        series = try decoder.container(keyedBy: CodingKeys.self).readList(.series)
    }
}

/// `POST stories`. The server needs a picture or a game, and answers 429 when no place is free.
struct NewStory: Encodable, Sendable, Equatable {
    enum Content: Sendable, Equatable {
        /// The file id of a finished upload of the kind `story`.
        case photo(uploadID: String)
        case game(GameShare)
    }

    static let maxCaption = 300

    let content: Content
    /// The file id of a picture of one's own behind a game. Nil is the picture of the game.
    var picture: String?
    var caption: String?
    /// Nil is one day. Older servers do not read it, so it must not be promised there.
    var days: Int?

    private enum CodingKeys: String, CodingKey { case media, upload_id, caption, duration_days }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch content {
        case .photo(let id): try c.encode(id, forKey: .upload_id)
        case .game(let share):
            try c.encode(share, forKey: .media)
            try c.encodeIfPresent(picture, forKey: .upload_id)
        }
        try c.encodeIfPresent(caption, forKey: .caption)
        try c.encodeIfPresent(days, forKey: .duration_days)
    }
}

/// `POST stories/batch`: photos that go live together. A game can only be an address in a caption.
struct NewPhotoStories: Encodable, Sendable, Equatable {
    struct Photo: Encodable, Sendable, Equatable {
        let upload_id: String
        var caption: String?
    }

    static let most = 20

    /// At least two, in the order they play.
    let photos: [Photo]
    var duration_days: Int?
}
