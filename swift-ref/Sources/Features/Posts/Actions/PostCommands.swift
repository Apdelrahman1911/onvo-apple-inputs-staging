import SwiftUI
import UIKit

/// Everything a person can do with a post, with the sign-in, the request and the words for it.
///
///     private var commands = PostCommands()
///     Button { commands.toggle(.like, post) } label: { … }
@MainActor
struct PostCommands: DynamicProperty {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(EngagementStore.self) private var engagement
    @Environment(\.postDesk) private var desk

    var viewer: String? { app.status?.user.id }

    /// A guest who signs in for an action gets a new session before the action runs, so
    /// everything that changes something asks for the one of that moment.
    private var session: MemberSession { app.session }

    // MARK: Reading

    func isOn(_ kind: EngagementStore.Kind, _ post: Message) -> Bool { engagement.isOn(kind, post) }
    func count(_ kind: EngagementStore.Kind, _ post: Message) -> Int { engagement.count(kind, post) }

    func permissions(_ post: Message, threadOwner: Author? = nil) -> PostPermissions {
        PostPermissions(post, me: viewer, isOwnGuest: engagement.threads.ownGuestReplies.contains(post.id),
                        threadOwner: threadOwner?.id, likes: count(.like, post), reposts: count(.repost, post))
    }

    // MARK: Going somewhere

    func open(_ post: Message) {
        guard let id = post.postId else { return }
        session.engagement.threads.remember([post])
        router.open(.thread(postId: id, messageId: post.threadFocus))
    }

    /// Opens the thread with the keyboard up.
    func reply(_ post: Message) {
        guard let id = post.postId else { return }
        router.asMember(.post) {
            session.engagement.threads.startsReply = id
            open(post)
        }
    }

    // MARK: Reactions

    func toggle(_ kind: EngagementStore.Kind, _ post: Message) {
        router.asMember(kind == .save ? .save : .react) {
            Haptics.play(kind == .save ? .select : .tap)
            session.engagement.toggle(kind, post, changes: session.posts)
        }
    }

    func showReactions(_ post: Message, first: InteractionsRequest.Tab = .likes) {
        // Who reposted a post that only some may see is nobody's business.
        desk?.sheet = .reactions(InteractionsRequest(messageId: post.id, initial: first, likeCount: count(.like, post),
                                                     repostCount: post.canRepost ? count(.repost, post) : 0))
    }

    // MARK: Taking it elsewhere

    func quote(_ post: Message) {
        router.asMember(.post) { desk?.sheet = .quote(post) }
    }

    func share(_ post: Message) {
        if let item = ShareItem.post(post) { desk?.sheet = .share(item) }
    }

    func copyLink(_ post: Message, threadOwner: Author? = nil) {
        guard let url = PostLink.url(base: OnvoConfig.webBaseURL, of: post, threadOwner: threadOwner) else { return }
        UIPasteboard.general.url = url
        app.toasts.success(tr("postMenu.linkCopied"))
    }

    func copyText(_ post: Message) {
        UIPasteboard.general.string = post.body
        app.toasts.success(tr("feed.menu.textCopied"))
    }

    // MARK: Own posts

    func edit(_ post: Message) { desk?.sheet = .edit(post) }
    func askToDelete(_ post: Message) { desk?.deleting = post }

    func delete(_ post: Message) {
        guard let postID = post.postId else { return }
        Task { [app, session] in
            do {
                // The server also answers "done" when it deleted nothing.
                struct Answer: Decodable { let affected: Int? }
                let answer: Answer = try await app.api.client.request(.delete("messages", body: IdsBody([post.id])))
                guard answer.affected != 0 else {
                    app.toasts.error(tr("feed.delete.failed"))
                    session.posts.post(.threadChanged(postID: postID))
                    return
                }
                session.posts.post(post.isComment ? .removedReply(messageID: post.id, postID: postID) : .removed(postID: postID))
                if post.isComment, post.parentMessageId == nil || post.parentMessageId == session.engagement.threads.post(postID)?.id {
                    session.posts.post(.replied(postID: postID, by: -1))
                }
                app.toasts.success(tr(post.isComment ? "feed.delete.reply.done" : "postMenu.deleted"))
            } catch {
                PostFailure.show(error)
            }
        }
    }

    // MARK: Posts of others

    func report(_ post: Message) {
        router.asMember(.general) {
            let target = post.isComment ? ReportTarget(kind: .message, id: post.id)
                : ReportTarget(kind: .post, id: post.postId ?? post.id)
            router.present(.report(target))
        }
    }

    func block(_ author: Author) {
        router.asMember(.general) { desk?.blocking = author }
    }

    func hide(_ post: Message) {
        router.asMember(.general) { Task { await setHidden(true, post) } }
    }

    private func setHidden(_ isHidden: Bool, _ post: Message) async {
        guard let id = post.postId else { return }
        do {
            try await app.api.feed.setHidden(isHidden, postId: id)
            session.posts.post(isHidden ? .hidden(postID: id) : .shown(postID: id))
            guard isHidden else { return }
            app.toasts.success(tr("postMenu.hidden"), action: Toast.Action(title: tr("feed.menu.undo")) {
                Task { await setHidden(false, post) }
            })
        } catch {
            PostFailure.show(error)
        }
    }
}
