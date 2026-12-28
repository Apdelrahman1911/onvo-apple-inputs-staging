import Foundation

/// One message in a direct chat or a group.
struct ChatMessage: Identifiable, Hashable, Sendable {
    let id: String
    let senderId: String
    /// Direct chats only.
    let recipientId: String?
    var body: String?
    let mediaType: String?
    /// A shared game, an invitation or a room.
    var game: GameRef?
    /// An attachment this app must not load: `media_url` is any text the sender chose.
    let hasOtherAttachment: Bool
    /// What the story this message answers showed: the title of a game, or the word "photo".
    /// Nil when the viewer can not open the story any more.
    let storyLabel: String?
    var reply: ChatQuote?
    var mentions: [ChatMention]
    var reactions: [ChatReaction]
    var editedAt: Date?
    /// Unsent. Body, media and reactions are gone.
    var removed: Bool
    var isSeen: Bool
    /// Direct chats only.
    let readAt: Date?
    let createdAt: Date
    /// Groups only.
    let author: Author?
    /// Direct chats only.
    var tag: MessageTag?

    var isStoryReply: Bool { mediaType == "story" }

    /// The viewer's own reaction. There is one at most.
    var myReaction: String? { reactions.first(where: \.mine)?.emoji }

    /// Shows a reaction before the server answers. Nil or the same emoji takes it away.
    mutating func react(_ emoji: String?) {
        let old = myReaction
        if let old, let index = reactions.firstIndex(where: { $0.emoji == old }) {
            reactions[index].count -= 1
            reactions[index].mine = false
            if reactions[index].count < 1 { reactions.remove(at: index) }
        }
        guard let emoji, emoji != old else { return }
        if let index = reactions.firstIndex(where: { $0.emoji == emoji }) {
            reactions[index].count += 1
            reactions[index].mine = true
        } else {
            reactions.append(ChatReaction(emoji: emoji, count: 1, mine: true))
        }
    }
}

extension ChatMessage: Decodable {
    private enum CodingKeys: String, CodingKey {
        case id, senderId, recipientId, body, mediaType, mediaUrl, media, storyLabel, reply, mentions
        case reactions, editedAt, removed, isSeen, readAt, createdAt, author, tag
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeFlexibleID(forKey: .id)
        senderId = try c.decodeFlexibleID(forKey: .senderId)
        recipientId = c.readID(.recipientId)
        body = c.read(.body)
        mediaType = c.read(.mediaType)
        storyLabel = c.readText(.storyLabel)
        // Old direct messages hold any JSON here, even plain text.
        let game: GameRef? = c.read(.media)
        self.game = game
        let hasMedia = c.contains(.media) && !((try? c.decodeNil(forKey: .media)) ?? true)
        tag = c.read(.tag)
        hasOtherAttachment = game == nil && tag == nil && mediaType != "story" && (c.readText(.mediaUrl) != nil || hasMedia)
        reply = c.read(.reply)
        mentions = c.readList(.mentions)
        reactions = c.readList(.reactions)
        editedAt = c.readDate(.editedAt)
        removed = c.read(.removed, or: false)
        isSeen = c.read(.isSeen, or: false)
        readAt = c.readDate(.readAt)
        author = c.read(.author)
        // The order of a chat depends on it, so a message without a time is not a message.
        guard let date = c.readDate(.createdAt) else {
            throw DecodingError.dataCorruptedError(forKey: .createdAt, in: c, debugDescription: "No date")
        }
        createdAt = date
    }
}
