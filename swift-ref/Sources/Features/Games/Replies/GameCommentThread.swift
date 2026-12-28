import SwiftUI

/// A comment with the replies below it.
struct GameCommentThread: View {
    let comment: GameComment
    let replies: RepliesModel
    let creator: String
    let ownVote: Int?
    let isMember: Bool
    /// The comment a notification was about.
    let highlighted: String?
    let actions: GameCommentRow.Actions

    var body: some View {
        let thread = replies.thread(of: comment)
        VStack(alignment: .leading, spacing: 0) {
            row(comment, isReply: false, isThreadOpen: thread != nil)
            if let thread {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(thread.items) { reply in
                        row(reply, isReply: true, isThreadOpen: false)
                    }
                    ending(of: thread)
                }
                .padding(.leading, 46)
                .transition(.opacity)
            }
        }
        .onvoAnimation(value: thread?.items.map(\.id))
    }

    private func row(_ item: GameComment, isReply: Bool, isThreadOpen: Bool) -> some View {
        GameCommentRow(comment: replies.shown(item), creator: creator, ownVote: ownVote, isReply: isReply,
                       isMember: isMember, isThreadOpen: isThreadOpen, actions: actions)
            .padding(.top, 10)
            .background {
                RoundedRectangle.onvo(OnvoRadius.lg)
                    .fill(OnvoColor.accentSoft)
                    .padding(.horizontal, -10)
                    .opacity(highlighted == item.id ? 1 : 0)
            }
            .onvoAnimation(OnvoMotion.fade, value: highlighted)
            .id(item.id)
    }

    @ViewBuilder
    private func ending(of thread: RepliesModel.List) -> some View {
        if case .failed(let error) = thread.phase {
            InlineErrorState(error: error) { Task { await thread.load() } }.padding(.horizontal, -OnvoSpacing.page)
        } else if case .loading = thread.phase {
            SkeletonRow(avatar: 28).padding(.horizontal, -OnvoSpacing.page).padding(.vertical, 10).skeleton()
        } else if let error = thread.moreError {
            InlineErrorState(error: error) { Task { await thread.loadMore() } }.padding(.horizontal, -OnvoSpacing.page)
        } else if thread.hasMore {
            OnvoButton(tr("games.replies.more"), kind: .plain, size: .small, isLoading: thread.isLoadingMore) {
                Task { await thread.loadMore() }
            }
        }
    }
}
