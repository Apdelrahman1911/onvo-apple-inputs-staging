import SwiftUI

/// A post for the ear: in the order of the screen, with full numbers.
@MainActor
enum PostSpeech {
    static func words(_ post: Message, likes: Int, reposts: Int) -> String {
        var parts: [String?] = []
        if post.isComment {
            let name = post.replyTo.map { $0.username.map { "@" + $0 } ?? tr("compose.anon") }
            parts.append(name.map { tr("feed.card.replyingTo", ["name": $0]) })
        }
        parts.append(post.repostedBy.map { tr("post.repostedBy", ["name": $0.name]) })
        if let question = post.question {
            let author = question.isAnonymous ? Author.guest : question.author ?? .guest
            parts += [tr("feed.a11y.question", ["name": name(author)]), question.body,
                      ThreadAdapter.questionMessage(from: post).flatMap(attachment)]
        }
        parts += [name(post.writer), time(post.createdAt)]
        if !post.isPublic, !post.isComment {
            let audience = tr(post.audience == .private ? "compose.private" : "compose.followers")
            parts.append(tr("feed.a11y.audience", ["name": audience]))
        }
        parts.append(post.body)
        if post.counts.replies > 0 { parts.append(tr("feed.thread.replies", count: post.counts.replies)) }
        if reposts > 0 { parts.append(tr("feed.a11y.reposts", count: reposts)) }
        if likes > 0 { parts.append(tr("feed.a11y.likes", count: likes)) }
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    static func quote(_ quote: Message.Quote) -> String {
        let author = quote.isGuestAuthor ? Author.guest : quote.author ?? .guest
        let text = quote.body.flatMap { $0.isEmpty ? nil : $0 } ?? tr("feed.card.viewPost")
        return tr("feed.a11y.quote", ["name": name(author)]) + ". " + text
    }

    static func attachment(_ post: Message) -> String? {
        guard let media = post.attachment else { return nil }
        return switch media.content {
        case .game: tr("feed.a11y.game", ["title": media.title])
        case .movie: tr("feed.a11y.movie", ["title": media.title])
        case .tv: tr("feed.a11y.show", ["title": media.title])
        case .song: tr("feed.a11y.song", ["title": media.title])
        case nil: nil
        }
    }

    static func name(_ author: Author) -> String { author.isGuest ? tr("guest.name") : author.name }

    static func time(_ createdAt: String) -> String? {
        RelativeTime.date(from: createdAt).map { OnvoFormat.spoken($0) }
    }
}

/// The reactions, the profile and the whole menu as VoiceOver actions of one element.
struct PostSpeechActions: View {
    let post: Message
    var threadOwner: Author?
    var onReply: (() -> Void)?
    private var commands = PostCommands()
    @Environment(AppRouter.self) private var router

    init(post: Message, threadOwner: Author? = nil, onReply: (() -> Void)? = nil) {
        self.post = post
        self.threadOwner = threadOwner
        self.onReply = onReply
    }

    var body: some View {
        Button(tr(commands.isOn(.like, post) ? "feed.a11y.removeLike" : "post.like")) { commands.toggle(.like, post) }
        if post.canRepost {
            Button(tr(commands.isOn(.repost, post) ? "feed.a11y.undoRepost" : "post.repost")) { commands.toggle(.repost, post) }
        }
        if !post.isComment {
            Button(tr(commands.isOn(.save, post) ? "feed.a11y.unsave" : "post.bookmark")) { commands.toggle(.save, post) }
        }
        if !post.isGuestAuthor {
            Button(tr("feed.a11y.profile", ["name": post.writer.name])) { router.open(.profile(post.writer)) }
        }
        PostMenuItems(post: post, threadOwner: threadOwner, onReply: onReply)
    }
}
