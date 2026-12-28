import Foundation

/// A message in the outbox, with what this device knows about it.
struct OutboxEntry: Codable, Identifiable, Hashable, Sendable {
    /// The server answers this instead of an ID when it dropped the message without saying so.
    static let nowhere = "0"

    var message: OutboxMessage
    /// The time of the newest message in the chat when this one was written, by the server's
    /// clock. Anything older can not be this message.
    var after: Date?
    /// Set once the message was accepted.
    var serverID: String?
    /// "Try again" starts the time limit over.
    var retriedAt: Date?

    // Changes to a message that only exists here.
    var reaction: String?
    var editedAt: Date?
    var isRemoved = false

    init(_ message: OutboxMessage, after: Date? = nil) {
        self.message = message
        self.after = after
    }

    var id: String { message.id }
    var chat: ChatID { message.chat }
    /// Looks like any other sent message, and nothing in the app may tell the difference.
    var isOnlyHere: Bool { serverID == Self.nowhere }

    var isOpen: Bool { message.state == .sending || message.state == .waiting }

    /// The server may have this message although the answer got lost.
    func matches(_ other: ChatMessage) -> Bool {
        guard !other.removed, (other.body ?? "") == (message.body ?? "") else { return false }
        guard other.game?.id == message.game?.id, other.game?.kind == message.game?.kind,
              other.game?.room == message.game?.room else { return false }
        // The quote disappears when its original is unsent.
        if let quoted = other.reply?.id, quoted != message.reply?.id { return false }
        return after.map { other.createdAt > $0 } ?? true
    }

    /// The same row as the thread would show it.
    func shown(as viewer: String, date: Date) -> ChatMessage {
        ChatMessage(id: message.id, senderId: viewer, recipientId: nil, body: isRemoved ? "" : message.body,
                    mediaType: message.game == nil || isRemoved ? nil : "game",
                    game: isRemoved ? nil : message.game?.card, hasOtherAttachment: false, storyLabel: nil,
                    reply: isRemoved ? nil : message.reply, mentions: [],
                    reactions: reaction.map { [ChatReaction(emoji: $0, count: 1, mine: true)] } ?? [],
                    editedAt: editedAt, removed: isRemoved, isSeen: false, readAt: nil, createdAt: date, author: nil)
    }
}

/// An unfinished message.
struct ChatDraft: Codable, Hashable, Sendable {
    var text = ""
    var reply: ChatQuote?
    var game: QueuedGame?

    var isEmpty: Bool { reply == nil && game == nil && text.allSatisfy(\.isWhitespace) }
}

/// What the outbox keeps on disk.
struct OutboxArchive: Codable, Equatable, Sendable {
    var entries: [OutboxEntry] = []
    var drafts: [ChatID: ChatDraft] = [:]
}
