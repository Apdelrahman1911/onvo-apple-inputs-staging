import Foundation

/// What somebody wrote or built and did not send yet. It is on this device only.
///
/// It goes with a sign-out that the person chose, and before another account comes in. When the
/// server ended the login it stays for them, see `LeftWork`. A guest who signs in keeps it too.
@MainActor
enum UnsentWork {
    /// Every draft that outlives its screen has to be here. Two are not: `ChatOutboxStore` deletes
    /// chats when the next session opens, and `AppModel` replaces `UnsentReplies`.
    static func erase() async {
        // Taken before the first wait. What somebody writes from now on is newer and stays.
        let post = DraftTurn.next(), story = DraftTurn.next(), plan = PlanStore.turn
        QuoteModel.forgetUnsent()
        EditDrafts.forgetAll()
        // Not unsent, but just as private.
        ChatWallpapers.shared.erase()
        AnswerModel.forgetUnsent()
        AnswerDrafts.clean(keeping: nil)
        StoryShipping.forgetProblem()
        await PostDrafts.shared.remove(turn: post)
        await StoryDraftStore.shared.remove(turn: story)
        await ProjectBoard.signedOut()
        await PlanStore.shared.erase(turn: plan)
    }
}
