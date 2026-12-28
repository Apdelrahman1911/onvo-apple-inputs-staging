#if DEBUG
import SwiftUI

/// Rows for previews.
enum InboxSamples {
    static let maya = Author(id: "12", username: "maya", displayName: "Maya Haddad", membershipBadge: "plus")
    static let sami = Author(id: "14", username: "sami", displayName: "سامي العتيبي")

    static let entries: [InboxEntry] = [
        InboxEntry(DirectChat(peer: maya, lastMessage: message("901", from: "12", "Same time tonight?", ago: 40), unread: 2, muted: false)),
        InboxEntry(question: question, date: ago(300)),
        InboxEntry(GroupChat(groupId: "7", name: "Friday players", muted: false, unread: 4, count: 6,
                             avatarUrls: ["https://onvo.me/a.webp", "https://onvo.me/b.webp"], mentionId: "880", sender: "Omar",
                             updatedAt: ago(900), lastMessage: message("903", from: "31", nil, ago: 900, game: game))),
        InboxEntry(DirectChat(peer: sami, lastMessage: message("890", from: "1", "أشوفك في الغرفة بعد الصلاة", ago: 7_200), unread: 0, muted: true)),
        InboxEntry(question: hidden, date: ago(90_000)),
    ]

    static let question = Message(id: "325", body: "What made you start building games?", isAnonymous: true, senderVuse: "a",
                                  senderHint: .revealed(id: "g4f2a1", country: "JO", device: "iPhone"), createdAt: text(ago(300)))
    static let hidden = Message(id: "316", body: "…", isAnonymous: true, isSeen: true, createdAt: text(ago(90_000)),
                                flagged: true, flaggedReason: "harassment")
    static let named = Message(id: "52", body: "كيف رسمت غلاف اللعبة؟", author: maya, createdAt: text(ago(4_000)))
    static let sent = Message(id: "51", body: "Will there be a second season?", author: maya,
                              sentStatus: SentStatus(answered: false, receipt: .revealed(status: .seen)), createdAt: text(ago(4_000)))

    private static let game = GameRef(id: "slipstream", kind: .room, room: "r1", title: "Slipstream")

    private static func ago(_ seconds: TimeInterval) -> Date { Date().addingTimeInterval(-seconds) }
    private static func text(_ date: Date) -> String { ISO8601DateFormatter().string(from: date) }

    private static func message(_ id: String, from sender: String, _ body: String?, ago seconds: TimeInterval, game: GameRef? = nil) -> ChatMessage {
        ChatMessage(id: id, senderId: sender, recipientId: nil, body: body, mediaType: nil, game: game, hasOtherAttachment: false,
                    storyLabel: nil, reply: nil, mentions: [], reactions: [], editedAt: nil, removed: false, isSeen: true,
                    readAt: nil, createdAt: ago(seconds), author: nil)
    }
}

extension View {
    /// What the app gives every screen, without a login behind it.
    @MainActor func previewsApp() -> some View {
        let model = AppModel()
        return environment(model).environment(AppRouter()).environment(model.toasts).session(model.session)
    }
}
#endif
