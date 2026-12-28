import Foundation

/// The chips above the inbox. The raw values are those of the web address.
enum InboxFilter: Hashable, Sendable {
    case all, chats, anonymous, groups, games
    /// What players wrote about one of my games.
    case feedback(MessageTag)

    /// The ones that are always there.
    static let fixed: [InboxFilter] = [.all, .chats, .anonymous, .groups, .games]

    /// Every message is a row of its own, and not every person.
    var listsMessages: Bool {
        switch self {
        case .games, .feedback: true
        case .all, .chats, .anonymous, .groups: false
        }
    }
}

/// One row of the inbox: a chat, a group or a question.
struct InboxEntry: Identifiable, Equatable, Sendable {
    enum Content: Equatable, Sendable {
        case direct(DirectChat)
        case group(GroupChat)
        case question(Message)
        /// A question to somebody else. Its author is the person who was asked.
        case sent(Message)
    }

    /// The same for as long as the row stands for the same thing, so a chat with a new
    /// message moves to the top instead of being replaced.
    let id: String
    let date: Date
    let content: Content

    /// - Parameter isShare: for the list of shared games, where one person can fill several rows.
    init(_ chat: DirectChat, isShare: Bool = false) {
        id = isShare ? "share:d:\(chat.lastMessage.id)" : "direct:\(chat.peer.id)"
        date = chat.lastMessage.createdAt
        content = .direct(chat)
    }

    init(_ chat: GroupChat, isShare: Bool = false) {
        id = isShare ? "share:g:\(chat.lastMessage?.id ?? chat.groupId)" : "group:\(chat.groupId)"
        date = (isShare ? chat.lastMessage?.createdAt : chat.updatedAt) ?? chat.lastMessage?.createdAt ?? .distantPast
        content = .group(chat)
    }

    init(question: Message, date: Date) {
        id = "question:\(question.id)"
        self.date = date
        content = .question(question)
    }

    init(sent: Message, date: Date) {
        id = "sent:\(sent.id)"
        self.date = date
        content = .sent(sent)
    }

    /// Newest first. Rows of the same moment keep a fixed order.
    static func isBefore(_ a: InboxEntry, _ b: InboxEntry) -> Bool {
        a.date == b.date ? a.id < b.id : a.date > b.date
    }
}
