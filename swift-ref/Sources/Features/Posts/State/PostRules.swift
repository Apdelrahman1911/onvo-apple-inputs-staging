import Foundation

extension Message {
    /// A reply below a post. Rows from before June 2026 do not say so and count as posts.
    var isComment: Bool { isRoot == false }

    /// Nobody to visit, follow or block: an anonymous writer, or an account that is gone.
    var isGuestAuthor: Bool { isAnonymous || author?.isGuest ?? true }

    /// The author, or the guest when the writer has to stay unknown.
    var writer: Author { isGuestAuthor ? .guest : author ?? .guest }

    /// Can this person open the message in its thread, and at which reply.
    var threadFocus: String? { isComment ? id : nil }
}

extension Message.Quote {
    var isGuestAuthor: Bool { isAnonymous || author?.isGuest ?? true }
}

/// What this person may do with a post or a reply. The menu and VoiceOver both follow it.
struct PostPermissions: Equatable {
    var canQuote = false
    var canShare = false
    var canCopyLink = false
    var canCopyText = false
    var canSeeReactions = false
    var canEdit = false
    var canDelete = false
    var canReport = false
    var canHide = false
    var canBlock = false

    /// - Parameters:
    ///   - me: the viewer's account, nil for a guest.
    ///   - isOwnGuest: an anonymous reply this person wrote in this session. The server returns
    ///     it as the guest's, so nothing else tells.
    ///   - threadOwner: who the post around a reply belongs to, when it is known.
    init(_ message: Message, me: String?, isOwnGuest: Bool = false, threadOwner: String? = nil,
         likes: Int? = nil, reposts: Int? = nil) {
        let isOwn = isOwnGuest || (me != nil && message.author?.id == me)
        canQuote = message.canRepost
        canShare = message.canRepost
        canCopyLink = message.isPublic && message.postId != nil
        canCopyText = message.body?.contains { !$0.isWhitespace } ?? false
        canSeeReactions = (likes ?? message.counts.likes) > 0
            || message.canRepost && (reposts ?? message.counts.reposts) > 0
        canEdit = isOwn
        // A reply goes with whoever wrote it, and with the owner of the thread. A guest has no login to prove it with.
        canDelete = message.isComment ? me != nil && (isOwn || threadOwner == me) : isOwn
        canReport = !isOwn
        canHide = !isOwn && !message.isComment && message.postId != nil
        canBlock = !isOwn && !message.isGuestAuthor
    }
}

/// The one address of a post that is shared and copied.
enum PostLink {
    /// - Parameter owner: the username of the post's author. Without one the address goes
    ///   through a page that knows.
    static func url(base: URL, owner: String?, postID: String, replyID: String? = nil) -> URL {
        let url = if let owner, !owner.isEmpty {
            base.appendingPathComponent(owner).appendingPathComponent("msg").appendingPathComponent(postID)
        } else {
            base.appendingPathComponent("thread").appendingPathComponent(postID)
        }
        guard let replyID, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        parts.fragment = "reply-" + replyID
        return parts.url ?? url
    }

    static func url(base: URL, of message: Message, threadOwner: Author? = nil) -> URL? {
        guard let post = message.postId else { return nil }
        let owner = message.isComment ? threadOwner : message.author
        let name = owner.flatMap { $0.isGuest ? nil : $0.username }
        return url(base: base, owner: name, postID: post, replyID: message.isComment ? message.id : nil)
    }
}
