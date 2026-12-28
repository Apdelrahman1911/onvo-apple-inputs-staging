import Foundation
import Observation

/// One post with its replies.
@MainActor @Observable
final class ThreadModel {
    enum Phase: Equatable {
        case loading, loaded
        /// Deleted, or not for this person.
        case unavailable
        case failed(offline: Bool)
    }

    let postID: String
    /// The reply a link or a notification is about.
    let focus: String?

    private(set) var thread: Thread?
    private(set) var phase = Phase.loading
    /// The replies are loaded, and not only the post that was known from a list.
    private(set) var hasReplies = false
    private(set) var isLoadingMore = false
    private(set) var moreFailed = false
    private(set) var hasMore = false
    /// Replies that arrived while somebody was reading further up.
    private(set) var firstNew: String?
    /// The post is gone or was hidden from here, so the page closes.
    private(set) var isOver = false
    private(set) var limit = 8
    /// Counts loaded pages, also those that brought nothing new.
    private(set) var pages = 0
    /// Set by the view. Only the thread somebody looks at closes when they hide its post.
    @ObservationIgnored var isOnScreen = false

    @ObservationIgnored private var cursor: String?
    /// Always shown, wherever they stand: the wanted reply and new ones.
    private var wanted: Set<String>
    private var folds = ReplyTree.Folds()
    @ObservationIgnored private var revision = 0
    /// Nil while nothing is loading.
    @ObservationIgnored private var changedWhileLoading: [PostChanges.Change]?
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var hasReportedOpen = false
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var api: OnvoAPI?
    @ObservationIgnored private var engagement: EngagementStore?

    init(postID: String, focus: String?) {
        self.postID = postID
        // A list also names the post itself, or a reply that is only on its way.
        self.focus = focus.flatMap { Int64($0) == nil ? nil : $0 }
        wanted = Set([focus].compactMap { $0 })
    }

    deinit { listener?.cancel() }

    /// Runs before the first frame, so a post that is known from a list is there at once. A
    /// guest who signs in here keeps the page and gets another session.
    func connect(api: OnvoAPI, engagement: EngagementStore, changes: PostChanges?) {
        guard self.engagement !== engagement else { return }
        self.api = api
        self.engagement = engagement
        thread = thread ?? engagement.threads.post(postID).map(ThreadAdapter.thread(from:))
        listener?.cancel()
        guard let changes else { return }
        engagement.threads.follow(changes)
        let updates = changes.updates()
        listener = Task { [weak self] in
            for await change in updates { self?.apply(change) }
        }
    }

    // MARK: Rows

    var tree: ReplyTree? {
        guard hasReplies, let thread else { return nil }
        return ReplyTree(thread, pending: engagement?.threads.pending[postID] ?? [], limit: limit, wanted: wanted, folds: folds)
    }

    func toggle(_ reply: String, isOpen: Bool) { folds.toggle(reply, isOpen: isOpen) }

    func showMore() { limit += 10 }

    func reply(_ id: String) -> Message? { thread?.replies.first { $0.id == id } }

    func sawNew() { firstNew = nil }

    /// The reply this page was opened for has a row to go to.
    var showsFocus: Bool {
        guard let focus else { return false }
        return tree?.rows.contains { $0.id == focus } ?? false
    }

    // MARK: Loading

    /// A pull. It runs on its own, because SwiftUI may cancel the pull when the page redraws.
    func refresh() async { await Task { await load() }.value }

    func load() async {
        guard let api, let engagement else { return }
        revision += 1
        let current = revision, start = Date()
        changedWhileLoading = []
        if thread == nil {
            phase = .loading
            if let saved = await api.posts.savedThread(postID), revision == current { show(saved, isSaved: true) }
        }
        defer { if revision == current { changedWhileLoading = nil } }
        do {
            let page = try await api.posts.openThread(postID)
            var linked: [Message] = []
            if let focus, reply(focus) == nil, !page.items.contains(where: { $0.id == focus }), page.hasMore {
                linked = await wantedBranch(focus, api)
            }
            guard revision == current else { return }
            guard var loaded = parsed(page.items) else { return close() }
            engagement.adopt(page.items + linked, requestedAt: start)
            if hasReplies, let thread { loaded = thread.refreshed(with: loaded, isWhole: !page.hasMore) }
            loaded.mergeReplyPage(linked)
            // What was sent, edited or deleted meanwhile may be missing in this answer.
            for change in changedWhileLoading ?? [] {
                guard let next = loaded.after(change) else { return close() }
                loaded = next
            }
            if !hasReplies || !page.hasMore || cursor == nil { cursor = page.hasMore ? page.nextCursor : nil }
            show(loaded)
            engagement.threads.remember([loaded.answer])
            if !hasReportedOpen {
                hasReportedOpen = true
                await engagement.events.open(loaded.answer.id)
            }
        } catch {
            guard revision == current, let error = APIError.shown(error) else { return }
            if [401, 403, 404].contains(error.httpStatus) { return close() }
            // The post came from a list. Its replies may still be on the phone from the last visit.
            if !hasReplies, let saved = await api.posts.savedThread(postID), revision == current { show(saved, isSaved: true) }
            guard revision == current else { return }
            if thread == nil {
                phase = .failed(offline: error.httpStatus == 0)
            } else if !hasReplies {
                moreFailed = true
            } else if NetworkStatus.shared.isOnline {
                // What is on screen stays. Offline there is a line on the page already.
                PostFailure.show(error)
            }
        }
    }

    /// A reply that was deleted must not keep anybody from the post.
    private func wantedBranch(_ id: String, _ api: OnvoAPI) async -> [Message] {
        (try? await api.posts.threadPage(postId: postID, focus: id))?.items ?? []
    }

    private func parsed(_ items: [Message]) -> Thread? {
        let known = thread?.answer.id ?? engagement?.threads.post(postID)?.id
        guard let thread = ThreadAdapter.thread(from: items, knownAnswerId: known), thread.postId == postID else { return nil }
        return thread
    }

    private func show(_ loaded: Thread, isSaved: Bool = false) {
        thread = loaded
        phase = .loaded
        hasReplies = true
        hasMore = cursor != nil
        moreFailed = false
        if !isSaved { loadedAt = Date() }
    }

    private func show(_ saved: [Message], isSaved: Bool) {
        if let saved = parsed(saved) { show(saved, isSaved: isSaved) }
    }

    private func close() {
        engagement?.threads.forget(postID)
        thread = nil
        hasReplies = false
        phase = .unavailable
    }

    func loadMore() async {
        guard hasReplies else { return await load() }
        guard let api, let cursor, !isLoadingMore else { return }
        isLoadingMore = true
        moreFailed = false
        defer { isLoadingMore = false }
        let start = Date()
        do {
            let page = try await api.posts.threadPage(postId: postID, cursor: cursor)
            engagement?.adopt(page.items, requestedAt: start)
            thread?.mergeReplyPage(page.items)
            self.cursor = page.nextCursor == cursor ? nil : page.nextCursor
            hasMore = self.cursor != nil
            pages += 1
        } catch {
            guard let error = APIError.shown(error) else { return }
            if [401, 403, 404].contains(error.httpStatus) { close() } else { moreFailed = true }
        }
    }

    /// The person comes back to this page after a while.
    /// - Parameter isAtEnd: the last reply is on screen, so new ones appear before the eyes.
    func refreshIfOld(isAtEnd: Bool) async {
        // Rows from the phone have no time: they are old whenever somebody comes back to them.
        guard hasReplies, loadedAt.map({ Date().timeIntervalSince($0) >= 60 }) ?? true else { return }
        let known = Set(thread?.replies.map(\.id) ?? [])
        await load()
        // A page that was never loaded brings old replies, not new ones.
        let new = (thread?.replies ?? []).filter { !known.contains($0.id) }
        guard !known.isEmpty, !hasMore, !new.isEmpty else { return }
        wanted.formUnion(new.map(\.id))
        if !isAtEnd { firstNew = new.first?.id }
    }

    // MARK: Changes

    private func apply(_ change: PostChanges.Change) {
        // A new page already counts its replies.
        if case .replied = change {} else { changedWhileLoading?.append(change) }
        switch change {
        case .hidden(let post) where post == postID: isOver = isOnScreen || isOver
        case .threadChanged(let post) where post == postID: Task { await load() }
        default:
            if case .arrived(let message) = change, message.postId == postID {
                wanted.insert(message.id)
                folds.forgetClosed()
            }
            guard let thread else { return }
            if let next = thread.after(change) {
                if next != thread { self.thread = next }
            } else {
                isOver = true
                close()
            }
        }
    }
}

extension PostsAPI {
    /// The first page of a thread, kept on the phone for the next time without a connection.
    fileprivate func openThread(_ post: String) async throws -> ArrayPage<Message> {
        let page = try await client.freshArray(Self.first(post), of: Message.self)
        let next = page.hasMore ? page.nextCursor : nil
        return ArrayPage(items: page.items, nextCursor: next, hasMore: next != nil)
    }

    fileprivate func savedThread(_ post: String) async -> [Message]? {
        await client.cached(Self.first(post), as: [Message].self)
    }

    private static func first(_ post: String) -> Endpoint {
        .get("posts/\(post)", query: ["limit": "30"], cache: true)
    }
}
