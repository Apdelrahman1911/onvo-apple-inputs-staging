import SwiftUI
import Observation

/// A reusable cursor-paginated list of `Thread`s built from a `Page<Message>`
/// fetcher, with optimistic like/bookmark. Backs category/bookmarks feeds and
/// any other "feed of answers" surface.
@MainActor @Observable
final class ThreadListModel: ThreadEngaging {
    typealias Fetch = @Sendable (_ cursor: String?) async throws -> Page<Message>

    enum LoadState: Equatable { case loading, loaded, failed(String) }

    var threads: [Thread] = []
    private(set) var state: LoadState = .loading
    private(set) var loadingMore = false
    private var cursor: String?
    private var hasMore = true
    private let fetch: Fetch

    init(fetch: @escaping Fetch) { self.fetch = fetch }

    func removeThread(_ id: String) { threads.removeAll { $0.id == id } }

    func loadInitial() async {
        guard threads.isEmpty else { return }
        state = .loading
        await fetchPage(reset: true)
    }
    func refresh() async { await fetchPage(reset: true) }

    func loadMoreIfNeeded(current: Thread) async {
        guard hasMore, !loadingMore, current.id == threads.last?.id else { return }
        await fetchPage(reset: false)
    }

    private func fetchPage(reset: Bool) async {
        if reset { cursor = nil; hasMore = true }
        guard hasMore else { return }
        loadingMore = !reset
        defer { loadingMore = false }
        do {
            let page = try await fetch(cursor)
            let mapped = page.items.map(ThreadAdapter.thread(from:))
            if reset { threads = [] }
            threads.appendDeduplicated(mapped)
            cursor = page.nextCursor
            hasMore = page.hasMore && page.nextCursor != nil
            state = .loaded
        } catch let error as APIError {
            if threads.isEmpty { state = .failed(error.message) }
            hasMore = false
        } catch {
            if threads.isEmpty { state = .failed(tr("toast.networkError")) }
            hasMore = false
        }
    }

    // Optimistic like / bookmark / repost come from `ThreadEngaging`.
}

/// Renders a `ThreadListModel` as a scrollable feed of `ThreadCard`s with
/// loading / empty / error states and pull-to-refresh.
struct ThreadFeedView: View {
    @Environment(AppModel.self) private var model
    let title: String
    var emptyMessage: String
    var emptyArt: EmptyArt
    var showsTitle: Bool
    @State private var vm: ThreadListModel

    init(title: String, emptyMessage: String, emptyArt: EmptyArt = .bookmarks, showsTitle: Bool = true, fetch: @escaping ThreadListModel.Fetch) {
        self.title = title
        self.emptyMessage = emptyMessage
        self.emptyArt = emptyArt
        self.showsTitle = showsTitle
        _vm = State(initialValue: ThreadListModel(fetch: fetch))
    }

    var body: some View {
        Group {
            if !vm.threads.isEmpty {
                ScrollView {
                    LazyVStack(spacing: OnvoSpacing.md) {
                        ForEach(vm.threads) { thread in
                            ThreadCard(
                                thread: thread,
                                onLike: { Task { await vm.toggleLike(model.api, thread: thread) } },
                                onBookmark: { Task { await vm.toggleBookmark(model.api, thread: thread) } },
                                onRepost: { Task { await vm.toggleRepost(model.api, thread: thread) } },
                                onDeleted: { vm.removeThread(thread.id) }
                            )
                            .task { await vm.loadMoreIfNeeded(current: thread) }
                        }
                        if vm.loadingMore { ProgressView().padding(.vertical, OnvoSpacing.lg) }
                    }
                    .padding(.horizontal, OnvoSpacing.md).padding(.top, OnvoSpacing.sm)
                }
                .refreshable { await vm.refresh() }
            } else {
                switch vm.state {
                case .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case .failed: ErrorStateView { Task { await vm.loadInitial() } }
                case .loaded: EmptyStateView(art: emptyArt, title: emptyMessage)
                }
            }
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(showsTitle ? title : "")
        .task { await vm.loadInitial() }
        .onReceive(NotificationCenter.default.publisher(for: .onvoReplyAdded)) { note in
            if let postId = note.userInfo?["postId"] as? String { vm.applyReplyAdded(postId: postId) }
        }
    }
}
