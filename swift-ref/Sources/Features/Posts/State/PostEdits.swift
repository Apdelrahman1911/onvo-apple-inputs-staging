import Foundation

extension Message {
    /// The same message with some parts replaced.
    func copy(body: String?? = nil, quote: Quote?? = nil, replies: Int = 0) -> Message {
        var counts = counts
        counts.replies = max(0, counts.replies + replies)
        return Message(
            id: id, postId: postId, parentMessageId: parentMessageId, quoteMessageId: quoteMessageId,
            body: body ?? self.body, mediaType: mediaType, mediaUrl: mediaUrl, attachment: attachment,
            isAnonymous: isAnonymous, isReply: isReply, isRoot: isRoot, visibility: visibility, isSeen: isSeen,
            isArchived: isArchived, senderVuse: senderVuse, author: author, repostedBy: repostedBy, counts: counts,
            viewer: viewer, question: question, quote: quote ?? self.quote, replyTo: replyTo, senderHint: senderHint,
            sentStatus: sentStatus, category: category, createdAt: createdAt, lastActivityAt: lastActivityAt,
            flagged: flagged, flaggedReason: flaggedReason, senderMuted: senderMuted, senderLabel: senderLabel)
    }

    /// This message after a change somewhere in the app. The message itself when nothing in it
    /// is concerned, nil when it has to go.
    func after(_ change: PostChanges.Change) -> Message? {
        switch change {
        case .created, .hidden, .shown, .arrived, .threadChanged:
            return self
        case .edited(let id, let text):
            if self.id == id { return copy(body: text) }
            guard let quote, quote.id == id else { return self }
            return copy(quote: Quote(id: quote.id, postId: quote.postId, body: text,
                                     isAnonymous: quote.isAnonymous, author: quote.author))
        case .removed(let post):
            if postId == post { return nil }
            // `quoteMessageId` stays, which draws "no longer available" in its place.
            return quote?.postId == post ? copy(quote: .some(nil)) : self
        case .removedReply(let id, _):
            return self.id == id ? nil : self
        case .removedAuthor(let user):
            if author?.id == user || repostedBy?.id == user || question?.author?.id == user { return nil }
            return quote?.author?.id == user ? copy(quote: .some(nil)) : self
        case .replied(let post, let number):
            return postId == post && !isComment ? copy(replies: number) : self
        }
    }
}

extension PagedList where Item == Message {
    func apply(_ change: PostChanges.Change) {
        for row in items {
            guard let new = row.after(change) else {
                remove(id: row.id)
                continue
            }
            if new != row { replace(new) }
        }
    }
}
