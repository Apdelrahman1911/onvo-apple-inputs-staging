import Foundation
import Observation

/// Where a card stands. It decides what a list does when a post is hidden or written.
enum PostContext: Equatable {
    case home, following
    /// Posts of everybody, newest first, for guests.
    case latest
    case topic
    case profile(userID: String)
    case bookmarks

    /// "Hide this post" is about feeds. Who opens a profile or the bookmarks wants to see everything.
    var removesHidden: Bool {
        switch self {
        case .home, .following, .latest, .topic: true
        case .profile, .bookmarks: false
        }
    }
}

/// A list of posts that follows every change made elsewhere in the app.
///
///     @State private var posts = PostListModel(.bookmarks) { $0.posts.bookmarksSource() }
///     PostList(model: posts)
///
/// It keeps its rows, its place and its requests while other screens cover it.
@MainActor @Observable
final class PostListModel {
    let context: PostContext
    private(set) var list: PagedList<Message>

    @ObservationIgnored private var makeSource: (OnvoAPI) -> PageSource<Message>
    @ObservationIgnored private var session: Session?
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var isStale = false
    /// Hidden posts with the row that stood above them, for "Undo".
    @ObservationIgnored private var hidden: [String: [(post: Message, above: String?)]] = [:]

    private struct Session {
        let api: OnvoAPI
        let engagement: EngagementStore
    }

    init(_ context: PostContext, source: @escaping (OnvoAPI) -> PageSource<Message>) {
        self.context = context
        makeSource = source
        list = PagedList(PageSource { _ in throw CancellationError() })
    }

    deinit { listener?.cancel() }

    /// Safe to call on every appearance. A guest who signs in gets another session, and with it
    /// other answers.
    func connect(api: OnvoAPI, engagement: EngagementStore, changes: PostChanges?) {
        guard session?.engagement !== engagement else { return }
        isStale = session != nil
        session = Session(api: api, engagement: engagement)
        listener?.cancel()
        guard let changes else { return }
        engagement.threads.follow(changes)
        let updates = changes.updates()
        listener = Task { [weak self] in
            for await change in updates { self?.apply(change) }
        }
    }

    // MARK: Loading

    func load() async {
        guard let session else { return }
        var isNew = isStale
        if case .idle = list.phase { isNew = true }
        isStale = false
        if isNew {
            await list.change(to: prepared(makeSource(session.api)))
        } else {
            await list.load()
        }
    }

    func refresh() async {
        if case .loaded = list.phase { await list.refresh() } else { await load() }
    }

    /// Shows other posts in the same place, such as another topic or a new ranking.
    func change(to source: @escaping (OnvoAPI) -> PageSource<Message>) async {
        makeSource = source
        hidden = [:]
        guard let session else { return }
        await list.change(to: prepared(source(session.api)))
    }

    private func prepared(_ source: PageSource<Message>) -> PageSource<Message> {
        guard let engagement = session?.engagement else { return source }
        // Home notes its pages by itself: some of them wait a while before they are shown.
        return context == .home ? source.patient() : source.patient().noted(in: engagement)
    }

    // MARK: Changes

    private func apply(_ change: PostChanges.Change) {
        switch change {
        case .hidden(let id) where context.removesHidden: withOnvoAnimation { hide(id) }
        case .shown(let id): withOnvoAnimation { show(id) }
        case .arrived(let post): withOnvoAnimation { add(post) }
        case .removed, .removedAuthor, .removedReply: withOnvoAnimation { list.apply(change) }
        default: list.apply(change)
        }
    }

    private func hide(_ id: String) {
        for (index, row) in list.items.enumerated() where row.postId == id {
            hidden[id, default: []].append((row, index == 0 ? nil : list.items[index - 1].id))
        }
        hidden[id]?.forEach { list.remove(id: $0.post.id) }
    }

    private func show(_ id: String) {
        for (post, above) in hidden.removeValue(forKey: id) ?? [] {
            let index = above.flatMap { above in list.items.firstIndex { $0.id == above } }.map { $0 + 1 }
            list.insert(post, at: index ?? 0)
        }
    }

    /// The own new post, on top of For you and of the own profile.
    private func add(_ post: Message) {
        guard case .loaded = list.phase, !post.isComment else { return }
        switch context {
        case .home: list.insert(post)
        case .profile(let user) where user == post.author?.id: list.insert(post)
        default: break
        }
    }
}

extension PageSource where Item == Message {
    /// Every page that arrives teaches the app about its posts: the newest likes, and what a
    /// thread can show before it is loaded.
    func noted(in engagement: EngagementStore) -> PageSource {
        PageSource(
            cached: { [cached] in
                let page = await cached()
                if let page { await engagement.threads.remember(page.items) }
                return page
            },
            load: { [load] position in
                let start = Date()
                let page = try await load(position)
                // A copy of the last visit knows nothing about likes since then.
                if page.failure == nil { await engagement.adopt(page.items, requestedAt: start) }
                await engagement.threads.remember(page.items)
                return page
            })
    }
}
