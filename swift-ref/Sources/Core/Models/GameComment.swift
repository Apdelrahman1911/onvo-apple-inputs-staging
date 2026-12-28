import Foundation

/// A comment on a game, or a reply to one. There are only these two levels.
struct GameComment: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let body: String
    let username: String
    let displayName: String?
    let avatarUrl: String?
    let marks: AccountMarks
    let createdAt: Date?
    let mine: Bool
    var replyCount: Int
    /// The author's rating of the game, not a rating of the comment.
    let stars: Int?
    var likes: Int
    var liked: Bool

    private enum CodingKeys: String, CodingKey {
        case id, body, username, displayName, avatarUrl, createdAt, mine, replyCount, stars, likes, liked
    }

    /// The member's own comment. The server only answers with its ID.
    init(id: String, body: String, author: Author, stars: Int?, createdAt: Date = Date()) {
        self.id = id
        self.body = body
        username = author.username
        displayName = author.displayName
        avatarUrl = author.avatarUrl
        marks = AccountMarks(author)
        self.createdAt = createdAt
        self.stars = stars
        mine = true
        replyCount = 0
        likes = 0
        liked = false
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        body = try c.decode(String.self, forKey: .body)
        username = try c.decode(String.self, forKey: .username)
        displayName = c.readText(.displayName)
        avatarUrl = c.readText(.avatarUrl)
        marks = try AccountMarks(from: decoder)
        createdAt = c.readDate(.createdAt)
        mine = c.read(.mine, or: false)
        replyCount = c.read(.replyCount, or: 0)
        stars = c.read(.stars)
        likes = c.read(.likes, or: 0)
        liked = c.read(.liked, or: false)
    }

    var name: String { displayName ?? "@" + username }

    mutating func setLiked(_ value: Bool) {
        guard value != liked else { return }
        liked = value
        likes = max(0, likes + (value ? 1 : -1))
    }
}

/// One page of comments. It also says who is looking, which the card of the game does not.
struct GameDiscussion: Decodable, Sendable {
    struct Viewer: Sendable, Hashable {
        /// The viewer's own vote.
        let rating: Int?
        /// The viewer made this game, so they can pin it but not rate it.
        let isCreator: Bool
    }

    let page: Page<GameComment>
    let viewer: Viewer

    private enum CodingKeys: String, CodingKey { case myRating, owner }

    init(from decoder: Decoder) throws {
        page = try Page(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        viewer = Viewer(rating: c.read(.myRating), isCreator: c.read(.owner, or: false))
    }
}
