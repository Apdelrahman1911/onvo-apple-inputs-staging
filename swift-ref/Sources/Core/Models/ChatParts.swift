import Foundation

/// The reactions the server accepts. The heart includes its variation selector (U+FE0F):
/// without it the server answers 422.
enum ChatEmoji: String, CaseIterable, Sendable {
    case heart = "\u{2764}\u{FE0F}"
    case laugh = "\u{1F602}"
    case fire = "\u{1F525}"
    case clap = "\u{1F44F}"
    case thumbsUp = "\u{1F44D}"
    case wow = "\u{1F62E}"
}

/// What a direct message belongs to: feedback that somebody sent about a game, to whoever made it.
struct MessageTag: Codable, Hashable, Sendable {
    let game: String
    let title: String
}

/// A tag of the inbox and how much there is under it.
struct MessageTagCount: Decodable, Hashable, Sendable {
    let game: String
    let title: String
    let count: Int
    let unread: Int

    var tag: MessageTag { MessageTag(game: game, title: title) }
}

struct ChatReaction: Codable, Hashable, Sendable {
    /// Text and not `ChatEmoji`, so a reaction added later still shows.
    let emoji: String
    var count: Int
    var mine: Bool
}

/// A member of the chat named in the text. The text holds "@username".
struct ChatMention: Codable, Hashable, Sendable, Identifiable {
    let id: String
    let username: String
}

/// The start of the message being answered. The server leaves it out once that is unsent.
struct ChatQuote: Codable, Hashable, Sendable {
    let id: String
    let senderId: String
    let author: String?
    let body: String?
    /// The title of a shared game.
    let title: String?
}

/// Why the viewer can not write to this person.
enum ChatRestriction: String, Hashable, Sendable {
    /// The viewer blocked this person.
    case blocking
    /// The person takes no messages, or only from some people.
    case paused, followers, following, verified, country
    /// A reason this build does not know. Writing is refused all the same.
    case other
}

extension ChatReaction {
    private enum CodingKeys: String, CodingKey { case emoji, count, mine }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        emoji = try c.decode(String.self, forKey: .emoji)
        count = c.read(.count, or: 1)
        mine = c.read(.mine, or: false)
    }
}

extension ChatMention {
    private enum CodingKeys: String, CodingKey { case id, username }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        username = try c.decode(String.self, forKey: .username)
    }
}

extension ChatQuote {
    private enum CodingKeys: String, CodingKey { case id, senderId, author, body, title }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        senderId = try c.decodeFlexibleID(forKey: .senderId)
        author = c.readText(.author)
        body = c.readText(.body)
        title = c.readText(.title)
    }
}
