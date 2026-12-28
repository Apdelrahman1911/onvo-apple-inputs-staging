#if DEBUG
import SwiftUI

/// A finished chat for previews, without a server.
struct ChatPreview<Page: View>: View {
    @ViewBuilder let page: (ChatModel) -> Page
    @State private var model = AppModel()
    @State private var chat: ChatModel?

    var body: some View {
        NavigationStack {
            if let chat { page(chat) }
        }
        .environment(model)
        .environment(model.router)
        .environment(model.toasts)
        .environment(model.play)
        .session(model.session)
        .onAppear { chat = ChatModel.sample(model) }
    }
}

extension ChatModel {
    static func sample(_ app: AppModel) -> ChatModel {
        let maya = InboxSamples.maya, sami = InboxSamples.sami, you = Author(id: "1", username: "you", displayName: "You")
        let chat = ChatModel(chat: .group("7"), viewer: you.id, api: app.api, outbox: app.session.outbox)
        func message(_ id: Int, _ author: Author, _ body: String?, ago minutes: Double, game: GameRef? = nil,
                     reply: ChatQuote? = nil, reactions: [ChatReaction] = [], removed: Bool = false) -> ChatMessage {
            ChatMessage(id: "\(id)", senderId: author.id, recipientId: nil, body: body, mediaType: game == nil ? nil : "game", game: game,
                        hasOtherAttachment: false, storyLabel: nil, reply: reply, mentions: [ChatMention(id: you.id, username: you.username)],
                        reactions: reactions, editedAt: nil, removed: removed, isSeen: true, readAt: nil,
                        createdAt: Date().addingTimeInterval(-minutes * 60), author: author)
        }
        let game = GameRef(id: "slipstream", kind: .invite, version: 1, title: "Slipstream")
        let items = [
            message(1, maya, "Same time tonight?", ago: 1_500),
            message(2, maya, "@you bring the headset", ago: 1_499),
            message(3, sami, "أشوفكم في الغرفة", ago: 60, reactions: [ChatReaction(emoji: "❤️", count: 2, mine: true)]),
            message(4, you, "On my way", ago: 30, reply: ChatQuote(id: "1", senderId: maya.id, author: maya.name, body: "Same time tonight?", title: nil)),
            message(5, you, "Laps first", ago: 29, game: game),
            message(6, sami, "", ago: 8, removed: true),
            message(7, maya, "🔥🔥", ago: 2),
        ]
        chat.fill(ChatSource.Answer(page: .init(items: items.reversed(), cursor: nil, hasMore: false, revision: "0"),
                                    group: ChatGroup(id: "7", name: "Friday players", muted: false, ownerId: you.id, members: [you, maya, sami])))
        return chat
    }
}

#Preview("Conversation") {
    ChatPreview { ChatView(chat: $0) }
}

#Preview("Conversation, Arabic, large text") {
    ChatPreview { ChatView(chat: $0) }
        .environment(\.layoutDirection, .rightToLeft)
        .dynamicTypeSize(.accessibility3)
}
#endif
