import SwiftUI

/// A conversation with one person. A link knows only the name, so the account is looked up first.
struct DirectChatView: View {
    let peer: ChatPeer
    @Environment(AppModel.self) private var model
    @Environment(ChatOutbox.self) private var outbox
    @State private var chat: ChatModel?
    @State private var error: APIError?
    @State private var attempt = 0

    var body: some View {
        Group {
            if let chat {
                ChatView(chat: chat)
            } else if let error {
                if error.httpStatus == 404 {
                    EmptyState(icon: .person, title: tr("notif.unavailable"))
                } else {
                    ErrorState(message: tr("inbox.chat.loadFailed")) { attempt += 1 }
                }
            } else {
                ChatSkeleton()
            }
        }
        .chatPage()
        .onAppear {
            if chat == nil, let author = peer.author { open(author.id, author) }
        }
        .task(id: attempt) { await find() }
    }

    private func open(_ id: String, _ person: Author?) {
        chat = ChatModel(chat: .direct(id), person: person, viewer: model.status?.user.id, api: model.api, outbox: outbox)
    }

    private func find() async {
        guard chat == nil else { return }
        error = nil
        do {
            let profile = try await model.api.users.profile(idOrUsername: peer.handle)
            open(profile.author.id, profile.author)
            chat?.opened(with: profile)
        } catch {
            self.error = APIError.shown(error)
        }
    }
}

/// A conversation in a private group.
struct GroupChatView: View {
    let id: String
    @Environment(AppModel.self) private var model
    @Environment(ChatOutbox.self) private var outbox
    @State private var chat: ChatModel?

    var body: some View {
        Group {
            if let chat { ChatView(chat: chat) } else { ChatSkeleton() }
        }
        .chatPage()
        .onAppear {
            guard chat == nil else { return }
            chat = ChatModel(chat: .group(id), viewer: model.status?.user.id, api: model.api, outbox: outbox)
        }
    }
}

private extension View {
    func chatPage() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OnvoColor.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            // The composer takes the place of the tabs.
            .composerReplacesTabs()
    }
}
