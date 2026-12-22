import Foundation

/// Optimistic like / bookmark / repost shared by every model that presents a
/// `[Thread]` (home timeline, profile, category & bookmark feeds). Each action
/// flips the viewer flag and count immediately, calls the API, then reconciles
/// with the server's result — rolling back on failure.
///
/// The mutations are addressed by thread id and re-resolve the row after every
/// `await`, because the list may have changed underneath (paged, refreshed,
/// removed) while the request was in flight.
@MainActor
protocol ThreadEngaging: AnyObject {
    var threads: [Thread] { get set }
}

@MainActor
extension ThreadEngaging {
    /// Bump a post's reply count in place (driven by `.onvoReplyAdded` when a reply
    /// lands from the thread screen) so the feed/profile stays in sync without a refetch.
    func applyReplyAdded(postId: String) {
        guard let i = threads.firstIndex(where: { $0.postId == postId && $0.answer.isRoot != false }) else { return }
        threads[i].answer.counts.replies += 1
    }

    func toggleLike(_ api: OnvoAPI, thread: Thread) async {
        guard let i = threads.firstIndex(where: { $0.id == thread.id }) else { return }
        let was = threads[i].answer.viewer.liked
        setLiked(thread.id, !was)
        do {
            let liked = was
                ? try await api.engage.unlike(messageId: thread.answer.id)
                : try await api.engage.like(messageId: thread.answer.id)
            setLiked(thread.id, liked)
        } catch {
            setLiked(thread.id, was)
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    func toggleBookmark(_ api: OnvoAPI, thread: Thread) async {
        guard let i = threads.firstIndex(where: { $0.id == thread.id }) else { return }
        let was = threads[i].answer.viewer.bookmarked
        setBookmarked(thread.id, !was)
        do {
            let bookmarked = was
                ? try await api.engage.unbookmark(messageId: thread.answer.id)
                : try await api.engage.bookmark(messageId: thread.answer.id)
            setBookmarked(thread.id, bookmarked)
        } catch {
            setBookmarked(thread.id, was)
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    func toggleRepost(_ api: OnvoAPI, thread: Thread) async {
        guard let i = threads.firstIndex(where: { $0.id == thread.id }) else { return }
        let was = threads[i].answer.viewer.reposted
        setReposted(thread.id, !was)
        do {
            if was { try await api.messages.unrepost(messageId: thread.answer.id) }
            else { _ = try await api.messages.repost(messageId: thread.answer.id) }
        } catch {
            setReposted(thread.id, was)
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    // MARK: Id-addressed flag mutations (idempotent; keep count ≥ 0)

    func setLiked(_ id: String, _ liked: Bool) {
        guard let i = threads.firstIndex(where: { $0.id == id }), threads[i].answer.viewer.liked != liked else { return }
        threads[i].answer.viewer.liked = liked
        threads[i].answer.counts.likes = max(0, threads[i].answer.counts.likes + (liked ? 1 : -1))
    }

    func setBookmarked(_ id: String, _ bookmarked: Bool) {
        guard let i = threads.firstIndex(where: { $0.id == id }) else { return }
        threads[i].answer.viewer.bookmarked = bookmarked
    }

    func setReposted(_ id: String, _ reposted: Bool) {
        guard let i = threads.firstIndex(where: { $0.id == id }), threads[i].answer.viewer.reposted != reposted else { return }
        threads[i].answer.viewer.reposted = reposted
        threads[i].answer.counts.reposts = max(0, threads[i].answer.counts.reposts + (reposted ? 1 : -1))
    }
}
