import SwiftUI

/// The newest comments on the game page, with the place to write one.
struct GameRepliesSection: View {
    let game: Game
    let model: GamePageModel
    let prompts: ReplyPrompts
    let focus: FocusState<Bool>.Binding
    /// The comment a notification was about.
    let wanted: String?
    let highlighted: String?
    /// Brings the composer on screen before it takes the keyboard.
    let write: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    private var replies: RepliesModel { model.replies }

    /// Three, or as many as it takes to show the one a notification was about.
    private var shown: ArraySlice<GameComment> {
        let items = replies.list.items
        let place = wanted.flatMap { replies.topComment(holding: $0) }.flatMap { top in items.firstIndex { $0.id == top.id } }
        return items.prefix(max(3, (place ?? 0) + 1))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("games.replies.title"), count: game.replyCount > 0 ? game.replyCount : nil)
            ReplyComposer(replies: replies, focus: focus)
            content
        }
    }

    @ViewBuilder
    private var content: some View {
        if case .failed(let error) = replies.list.phase {
            InfoNote(GameFailure.text(error, else: "games.replies.load.failed"), icon: .alert,
                     actionTitle: tr("games.error.retry")) { Task { await replies.load() } }
        } else if replies.list.isEmpty {
            // The field above says enough.
            EmptyView()
        } else if replies.list.items.isEmpty {
            SkeletonList(2) { SkeletonRow(avatar: 36) }.padding(.horizontal, -OnvoSpacing.page)
        } else {
            VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
                ForEach(shown) { comment in
                    GameCommentThread(comment: comment, replies: replies, creator: game.creator, ownVote: model.vote,
                                      isMember: app.isMember, highlighted: highlighted,
                                      actions: prompts.actions(replies) { _ in write() })
                }
            }
            .onvoAnimation(value: shown.map(\.id))
            if replies.list.items.count > shown.count || replies.list.hasMore {
                OnvoButton(tr("games.replies.all"), kind: .secondary, fullWidth: true) {
                    router.open(.gameReplies(GameTarget(game)))
                }
            }
        }
    }
}
