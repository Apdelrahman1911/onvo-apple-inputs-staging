import SwiftUI
import Observation

/// Drives the home timeline: cursor-paginated `feed/home`, mapped to `Thread`
/// cards. Optimistic engagement comes with the engagement module; this phase
/// proves the read path end-to-end.
@MainActor @Observable
final class TimelineModel: ThreadEngaging {
    enum LoadState: Equatable { case idle, loading, loaded, failed(String) }

    var threads: [Thread] = []
    private(set) var state: LoadState = .idle
    private(set) var isLoadingMore = false
    private var cursor: String?
    private var hasMore = true

    // Feed engagement: batch the ids of cards scrolled into view, flush to the
    // backend seen/resurface + ranking system (timeline.markSeen + impressions).
    private var pendingSeen: Set<Int> = []
    private var flushedSeen: Set<Int> = []

    func removeThread(_ id: String) { threads.removeAll { $0.id == id } }

    func onCardAppear(_ api: OnvoAPI, thread: Thread) async {
        guard let id = Int(thread.answer.id), !flushedSeen.contains(id) else { return }
        pendingSeen.insert(id)
        if pendingSeen.count >= 8 { await flushSeen(api) }
    }

    func flushSeen(_ api: OnvoAPI) async {
        guard !pendingSeen.isEmpty else { return }
        let ids = Array(pendingSeen)
        pendingSeen.removeAll()
        flushedSeen.formUnion(ids)
        try? await api.timeline.markSeen(ids: ids)
        try? await api.timeline.recordEvents(ids.map { .init(id: $0, type: "impression", dwell_ms: nil) })
    }

    /// True once we've fallen through to the global public feed (`posts.explore`)
    /// because the personalized fan-out feed was empty or exhausted.
    private var usingExplore = false

    func loadInitial(_ api: OnvoAPI) async {
        guard state != .loading, threads.isEmpty else { return }
        state = .loading
        do {
            // Cold open uses the native ranking (recency + engagement + follow +
            // country + affinity). The freshness-first mode is reserved for
            // pull-to-refresh, which is an explicit "show me what's new" signal.
            threads = try await loadFirstPage(api, refresh: false)
            state = .loaded
        } catch let error as APIError {
            state = .failed(error.message)
        } catch {
            state = .failed(tr("toast.networkError"))
        }
    }

    func refresh(_ api: OnvoAPI) async {
        do {
            // Pull-to-refresh = "what's NEW since I last looked" — pass
            // refresh=true so the ranker uses last_activity_at + a stronger
            // recency weight. Posts that just got a reply bubble to the top.
            threads = try await loadFirstPage(api, refresh: true)
            state = .loaded
        } catch {
            // Keep existing content on a failed refresh; surface the failure.
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    /// The personalized feed, falling back to the global public feed when the
    /// algorithm returns nothing — so the timeline is never empty.
    private func loadFirstPage(_ api: OnvoAPI, refresh: Bool = false) async throws -> [Thread] {
        var page = try await api.timeline.home(limit: 20, refresh: refresh)
        usingExplore = false
        if page.items.isEmpty {
            page = try await api.posts.explore(limit: 20)
            usingExplore = true
            cursor = page.nextCursor
            hasMore = page.hasMore && page.nextCursor != nil
        } else {
            cursor = page.nextCursor
            // Keep paging enabled even if the personalized feed has no more pages,
            // so the next load transitions into the global feed (never dead-ends).
            hasMore = true
        }
        return ThreadAdapter.cards(from: page.items)
    }

    // Optimistic like / bookmark / repost come from `ThreadEngaging`.

    func loadMoreIfNeeded(_ api: OnvoAPI, currentItem: Thread) async {
        guard hasMore, !isLoadingMore else { return }
        guard threads.suffix(4).contains(where: { $0.id == currentItem.id }) else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            if usingExplore {
                let page = try await api.posts.explore(cursor: cursor, limit: 20)
                appendPage(page)
            } else if let cursor {
                let page = try await api.timeline.home(cursor: cursor, limit: 20)
                appendPage(page)
                if self.cursor == nil { try await beginExplore(api) } // personalized feed done
            } else {
                try await beginExplore(api) // personalized feed was a single page
            }
        } catch {
            hasMore = false
        }
    }

    /// Switch to the global feed and append its first page (dedup keeps it clean).
    private func beginExplore(_ api: OnvoAPI) async throws {
        let page = try await api.posts.explore(limit: 20)
        usingExplore = true
        appendPage(page)
    }

    private func appendPage(_ page: Page<Message>) {
        threads.appendDeduplicated(ThreadAdapter.cards(from: page.items))
        cursor = page.nextCursor
        hasMore = page.nextCursor != nil && page.hasMore
    }
}
