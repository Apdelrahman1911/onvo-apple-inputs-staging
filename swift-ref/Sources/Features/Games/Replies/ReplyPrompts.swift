import SwiftUI

/// Questions about one comment: really delete it, or what is wrong with it.
@MainActor @Observable
final class ReplyPrompts {
    var deleting: GameComment?
    var reporting: GameComment?
    /// Lets a guest sign in first.
    @ObservationIgnored fileprivate var asMember: (@escaping () -> Void) -> Void = { $0() }

    fileprivate var isDeleting: Bool {
        get { deleting != nil }
        set { if !newValue { deleting = nil } }
    }

    /// What the rows do, the same on the game page and in the full list.
    func actions(_ replies: RepliesModel, reply: @escaping (GameComment) -> Void) -> GameCommentRow.Actions {
        GameCommentRow.Actions(
            like: { comment in
                Haptics.play(.tap)
                replies.toggleLike(comment)
            },
            reply: { comment in
                replies.replyingTo = comment
                reply(comment)
            },
            toggleThread: { comment in Task { await replies.toggleThread(of: comment) } },
            delete: { [weak self] in self?.deleting = $0 },
            report: { [weak self] comment in self?.asMember { self?.reporting = comment } }
        )
    }
}

extension View {
    /// Shows the questions, and says what became of the answers.
    func replyPrompts(_ prompts: ReplyPrompts, replies: RepliesModel) -> some View {
        modifier(ReplyPromptsModifier(prompts: prompts, replies: replies))
    }
}

private struct ReplyPromptsModifier: ViewModifier {
    @Bindable var prompts: ReplyPrompts
    let replies: RepliesModel
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        content
            .confirmationDialog(tr("games.replies.delete"), isPresented: $prompts.isDeleting, titleVisibility: .visible,
                                presenting: prompts.deleting) { comment in
                Button(tr("games.replies.delete"), role: .destructive) {
                    Haptics.play(.warning)
                    Task { await replies.delete(comment) }
                }
                Button(tr("confirm.cancel"), role: .cancel) {}
            } message: { comment in
                if comment.replyCount > 0 { Text(tr("games.replies.delete.thread")) }
            }
            .sheet(item: $prompts.reporting) { comment in
                ReportSheet(.gameReply(id: comment.id, game: replies.game)) { replies.forget(comment.id) }
            }
            // Without `self`, which holds the model that would hold this.
            .onAppear {
                replies.onNotice = { [toasts] in Self.say($0, toasts) }
                prompts.asMember = { [router] action in router.asMember(.general, action) }
            }
    }

    private static func say(_ notice: RepliesModel.Notice, _ toasts: ToastCenter) {
        switch notice {
        case .gone: toasts.info(tr("games.replies.gone"))
        case .likeFailed(let error): toasts.error(GameFailure.text(error, else: "games.replies.like.failed"))
        case .deleteFailed(let error): toasts.error(GameFailure.text(error, else: "games.replies.delete.failed"))
        }
    }
}
