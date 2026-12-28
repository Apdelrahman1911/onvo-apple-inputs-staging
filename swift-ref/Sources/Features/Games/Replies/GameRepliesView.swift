import SwiftUI

/// Everything people wrote about a game, newest first, with the composer in reach of the thumb.
struct GameRepliesView: View {
    let target: GameTarget
    @Environment(AppModel.self) private var app

    var body: some View {
        GameRepliesScreen(target: target, model: GamePageModel(game: target.id, card: target.card, api: app.api))
    }
}

private struct GameRepliesScreen: View {
    let target: GameTarget
    /// Knows the own vote and the maker, like the page this list belongs to.
    @State private var model: GamePageModel
    @State private var prompts = ReplyPrompts()
    @FocusState private var isWriting: Bool
    @Environment(AppModel.self) private var app
    @Environment(GameChoices.self) private var choices
    @Environment(Relationships.self) private var people
    @Environment(RoomBoard.self) private var rooms

    init(target: GameTarget, model: GamePageModel) {
        self.target = target
        _model = State(wrappedValue: model)
    }

    private var replies: RepliesModel { model.replies }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                OfflineBanner(tr("ui.offline.banner")).padding(.horizontal, -OnvoSpacing.page)
                content
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.sm)
            .readableWidth()
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshes { await replies.refresh() }
        .background(OnvoColor.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if canWrite {
                ReplyComposer(replies: replies, focus: $isWriting, isFloating: true)
                    .frame(maxWidth: OnvoSize.readable)
                    .padding(.horizontal, OnvoSpacing.md)
                    .padding(.vertical, OnvoSpacing.sm)
                    .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(tr("games.replies.title"))
        .navigationBarTitleDisplayMode(.inline)
        .replyPrompts(prompts, replies: replies)
        .task(id: ObjectIdentifier(choices)) {
            await model.startReplies(GamePageModel.Login(choices: choices, people: people, rooms: rooms, user: app.status?.user))
        }
        .onChange(of: NetworkStatus.shared.isOnline) { _, isOnline in
            if isOnline { Task { await replies.refresh() } }
        }
    }

    /// Links have no conversation, and a game that is gone takes no more words.
    private var canWrite: Bool {
        if case .failed(let error) = replies.list.phase, error.httpStatus == 404 { return false }
        return !model.isLink
    }

    @ViewBuilder
    private var content: some View {
        let list = replies.list
        if case .failed(let error) = list.phase {
            if error.httpStatus == 404 {
                EmptyState(art: .search, title: tr("games.unavailable.title"), message: tr("games.unavailable.body"))
            } else {
                ErrorState(error) { Task { await replies.load() } }
            }
        } else if list.isEmpty {
            EmptyState(icon: .comment, title: tr("games.replies.empty"), message: app.isMember ? tr("games.replies.write") : nil)
        } else if list.items.isEmpty {
            SkeletonList(7) { SkeletonRow(avatar: 36) }.padding(.horizontal, -OnvoSpacing.page)
        } else {
            ForEach(list.items) { comment in
                GameCommentThread(comment: comment, replies: replies, creator: model.game?.creator ?? "", ownVote: model.vote,
                                  isMember: app.isMember, highlighted: nil,
                                  actions: prompts.actions(replies) { _ in isWriting = true })
                    .onAppear { list.loadMore(after: comment) }
            }
            if let error = list.moreError {
                InlineErrorState(error: error) { Task { await list.loadMore() } }.padding(.horizontal, -OnvoSpacing.page)
            } else if list.hasMore {
                SkeletonRow(avatar: 36).padding(.horizontal, -OnvoSpacing.page).skeleton()
            }
        }
    }
}

#if DEBUG
#Preview("Replies") {
    NavigationStack { GameRepliesView(target: GameTarget(RoomSamples.games[0])).onvoDestinations() }.previewsApp()
}
#endif
