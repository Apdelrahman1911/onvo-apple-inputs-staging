import Foundation

extension EngagementStore {
    convenience init(api: OnvoAPI, unsent: UnsentReplies) {
        self.init(
            events: FeedEventReporter { try await api.feed.record($0) },
            threads: ThreadShelf(
                unsent: unsent,
                send: { reply in
                    try await api.posts.reply(postId: reply.postID, body: reply.body, parentMessageId: reply.parentID,
                                              isAnonymous: reply.isAnonymous)
                },
                find: { await Self.find($0, in: api.posts) }),
            send: { kind, id, isOn in
                switch kind {
                case .like: _ = try await api.engage.setLiked(isOn, messageId: id)
                case .save: _ = try await api.engage.setBookmarked(isOn, messageId: id)
                case .repost: try await api.engage.setReposted(isOn, messageId: id)
                }
            },
            failed: { _, error in PostFailure.show(error) })
    }

    /// Looks through the thread for a reply whose answer got lost on the way.
    private static func find(_ reply: PendingReply, in posts: PostsAPI) async -> Message? {
        // Clocks of phones and servers are never quite the same.
        let earliest = reply.writtenAt.addingTimeInterval(-20)
        var cursor: String?
        for _ in 0..<10 {
            guard let page = try? await posts.threadPage(postId: reply.postID, cursor: cursor) else { return nil }
            let match = page.items.first {
                $0.isComment && $0.author?.id == reply.author.id && $0.parentMessageId == reply.parentID
                    && $0.body?.trimmingCharacters(in: .whitespacesAndNewlines) == reply.body
                    && (RelativeTime.date(from: $0.createdAt) ?? .distantPast) >= earliest
            }
            if match != nil || page.nextCursor == nil { return match }
            cursor = page.nextCursor
        }
        return nil
    }
}

/// What went wrong with a post, in the words of the app. The server's own words are in English
/// and written for developers.
@MainActor
enum PostFailure {
    static func text(_ error: any Error) -> String? {
        guard let error = APIError.shown(error) else { return nil }
        return switch error.httpStatus {
        case 0: tr("toast.networkError")
        case 401: tr("toast.sessionExpired")
        case 404, 410: tr("notif.unavailable")
        case 429: tr("toast.rateLimited")
        default: tr("settings.account.actionError")
        }
    }

    static func show(_ error: any Error) {
        if let text = text(error) { ToastCenter.shared.error(text) }
    }
}
