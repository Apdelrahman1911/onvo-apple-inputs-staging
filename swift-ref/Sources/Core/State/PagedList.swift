import Foundation
import Observation

/// A list that loads page by page.
///
/// Rows stay on screen while they are refreshed, no row appears twice, and a slow old
/// response never replaces a newer one. The list owns its requests: a view that goes away
/// does not interrupt them, so coming back shows the result.
///
///     .task { await list.load() }
///     .refreshes { await list.refresh() }
///     ForEach(list.items) { row($0).onAppear { list.loadMore(after: $0) } }
@MainActor @Observable
final class PagedList<Item: Identifiable & Sendable> where Item.ID: Sendable {
    /// The state of the first page.
    enum Phase {
        case idle
        case loading
        case loaded
        /// Nothing to show. A failed refresh is in `refreshError` instead.
        case failed(APIError)

        fileprivate var isWaiting: Bool {
            if case .loaded = self { return false }
            return true
        }
    }

    private(set) var items: [Item] = []
    private(set) var phase = Phase.idle
    /// Newer rows are on their way and the ones on screen may be old.
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var refreshError: APIError?
    /// The next page failed. The list waits for `loadMore()` instead of trying on every scroll.
    private(set) var moreError: APIError?

    var hasMore: Bool { next != nil }

    /// The server answered and there is nothing.
    var isEmpty: Bool {
        if case .loaded = phase { return items.isEmpty }
        return false
    }

    /// Where the rows on screen come from.
    private enum Origin {
        case server
        /// The last visit. A fresh page replaces them, a failed one leaves them.
        case cache
        /// The source before `change(to:)`. They must not pass for rows of the new one.
        case oldSource
    }

    private var next: PagePosition?
    @ObservationIgnored private var source: PageSource<Item>
    @ObservationIgnored private var edits = PagedEdits<Item>()
    @ObservationIgnored private let prefetchDistance: Int
    /// Changes with the source. Responses to an older one are dropped.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var origin = Origin.server
    @ObservationIgnored private var head: Task<Void, Never>?
    @ObservationIgnored private var refreshAgain = false
    @ObservationIgnored private var tail: Task<Void, Never>?
    /// The row that came on screen last. A page can arrive after the reader reached the end.
    @ObservationIgnored private var lastSeen: Item.ID?

    init(_ source: PageSource<Item>, prefetchDistance: Int = 5) {
        self.source = source
        self.prefetchDistance = prefetchDistance
    }

    // MARK: First page

    /// Loads the first page once, or again after it failed. Safe to call on every appearance.
    func load() async {
        if case .loaded = phase, origin == .server, refreshError == nil { return }
        await startHead().value
    }

    /// Loads the first page again. Rows below it stay, so a reader keeps their place.
    func refresh() async {
        // What asked for this may be newer than the answer already on its way.
        if head != nil { refreshAgain = true }
        await startHead().value
    }

    /// Rows that somebody else knows already. They are there at once, and the first page replaces them.
    func start(with known: [Item]) {
        guard items.isEmpty, case .idle = phase, !known.isEmpty else { return }
        show(ListPage(items: PagedRows.unique(known)), from: .cache)
    }

    /// Shows another list in place, such as the next search. The old rows stay until the
    /// first page of the new one arrives.
    /// - Parameter known: rows of the new list that are at hand. They take the place of the old ones at once.
    func change(to source: PageSource<Item>, showing known: [Item]? = nil) async {
        self.source = source
        generation += 1
        head?.cancel()
        head = nil
        tail?.cancel()
        tail = nil
        isLoadingMore = false
        moreError = nil
        refreshError = nil
        lastSeen = nil
        if let known {
            show(ListPage(items: PagedRows.unique(known)), from: .cache)
        } else {
            origin = .oldSource
            if items.isEmpty { phase = .loading }
        }
        await startHead().value
    }

    private func startHead() -> Task<Void, Never> {
        if let head { return head }
        let current = generation
        let task = Task {
            repeat {
                refreshAgain = false
                await loadHead(current)
            } while refreshAgain && generation == current
            if generation == current { head = nil }
        }
        head = task
        return task
    }

    private func loadHead(_ current: Int) async {
        var isKnown = origin != .oldSource
        if case .loaded = phase { isRefreshing = true } else { (phase, isKnown) = (.loading, false) }
        if !isKnown, let page = await source.cached(), generation == current {
            show(ListPage(items: PagedRows.unique(page.items)), from: .cache)
            isRefreshing = true
        }

        let start = edits.beginRequest()
        defer { edits.endRequest(start) }
        do {
            let page = try await source.load(nil)
            guard generation == current else { return }
            if let failure = page.failure {
                // What is on screen is at least as new, unless it belongs to another list.
                if origin == .oldSource || phase.isWaiting { show(ListPage(items: PagedRows.unique(page.items), next: page.next), from: .cache) }
                refreshError = failure
                isRefreshing = false
                return
            }
            let rows = origin == .oldSource ? [] : items
            show(PagedRows.join(page, to: rows, keepingRest: origin == .server, next: next, edits: edits, since: start),
                 from: .server)
            refreshError = nil
            moreError = nil
            loadMoreNearEnd()
        } catch {
            guard generation == current else { return }
            headFailed(APIError.shown(error))
        }
        isRefreshing = false
    }

    private func show(_ page: ListPage<Item>, from origin: Origin) {
        items = page.items
        next = page.next
        phase = .loaded
        self.origin = origin
    }

    private func headFailed(_ error: APIError?) {
        if origin == .oldSource {
            items = []
            next = nil
            origin = .server
            phase = .loading
        }
        if case .loaded = phase {
            refreshError = error
        } else {
            phase = error.map(Phase.failed) ?? .idle
        }
    }

    // MARK: Following pages

    /// Call when a row appears. The next page starts shortly before the reader needs it.
    func loadMore(after item: Item) {
        lastSeen = item.id
        loadMoreNearEnd()
    }

    private func loadMoreNearEnd() {
        guard moreError == nil, items.suffix(prefetchDistance).contains(where: { $0.id == lastSeen }) else { return }
        startTail()
    }

    /// Loads the next page now, also after it failed.
    func loadMore() async {
        await startTail()?.value
    }

    @discardableResult
    private func startTail() -> Task<Void, Never>? {
        if let tail { return tail }
        // The position belongs to the rows on screen, and those may still be of the source before.
        // Rows of the last visit wait for the fresh page, and go on by themselves when it failed.
        guard hasMore, origin == .server || origin == .cache && refreshError != nil else { return nil }
        let current = generation
        isLoadingMore = true
        moreError = nil
        let task = Task {
            await loadTail(current)
            guard generation == current else { return }
            isLoadingMore = false
            tail = nil
        }
        tail = task
        return task
    }

    /// Goes on while pages bring nothing new: without a new row no row appears, and nothing
    /// would ask for the page after it.
    private func loadTail(_ current: Int) async {
        var repeated = 0
        while let position = next, repeated < 5 {
            let start = edits.beginRequest()
            defer { edits.endRequest(start) }
            do {
                let page = try await source.load(position)
                guard generation == current else { return }
                // A refresh or a removed row moved the end of the list meanwhile.
                guard next == position else { continue }
                let added = PagedRows.new(edits.applied(to: page.items, since: start), notIn: items)
                items += added
                next = page.next == position ? nil : page.next
                if !added.isEmpty { return }
                repeated += 1
            } catch {
                guard generation == current else { return }
                moreError = APIError.shown(error)
                return
            }
        }
        next = nil
    }

    // MARK: Changes

    /// Puts a newer version of a row in its place. Rows that are not in the list are ignored.
    func replace(_ item: Item) {
        edits.confirm(item.id, put(item))
    }

    func remove(id: Item.ID) {
        edits.confirm(id, take(id).mark)
    }

    func insert(_ item: Item, at index: Int = 0) {
        edits.confirm(item.id, add(item, at: index))
    }

    /// Shows the change at once, and takes it back if `send` throws.
    func replace(_ item: Item, send: () async throws -> Void) async throws {
        let old = items.first { $0.id == item.id }
        let mark = put(item)
        do {
            try await send()
            edits.confirm(item.id, mark)
        } catch {
            if edits.undo(item.id, mark), let old, let index = index(of: item.id) { items[index] = old }
            throw error
        }
    }

    /// Removes the row at once, and puts it back if `send` throws.
    func remove(id: Item.ID, send: () async throws -> Void) async throws {
        let current = generation
        let (mark, old) = take(id)
        do {
            try await send()
            edits.confirm(id, mark)
        } catch {
            // After `change(to:)` the row may not belong to this list.
            if edits.undo(id, mark), generation == current, let old, index(of: id) == nil {
                items.insert(old.item, at: min(old.index, items.count))
            }
            throw error
        }
    }

    /// Shows a new row at once. `send` returns the row as the server stored it, which takes its place.
    func insert(_ item: Item, at index: Int = 0, send: () async throws -> Item) async throws {
        let mark = add(item, at: index)
        do {
            let stored = try await send()
            _ = edits.undo(item.id, mark)
            guard let place = self.index(of: item.id) else { return }
            items.remove(at: place)
            insert(stored, at: place)
        } catch {
            _ = edits.undo(item.id, mark)
            items.removeAll { $0.id == item.id }
            throw error
        }
    }

    private func index(of id: Item.ID) -> Int? { items.firstIndex { $0.id == id } }

    private func put(_ item: Item) -> Int {
        if let index = index(of: item.id) { items[index] = item }
        return edits.record(.replaced(item), for: item.id)
    }

    private func add(_ item: Item, at index: Int) -> Int {
        items.removeAll { $0.id == item.id }
        items.insert(item, at: min(max(index, 0), items.count))
        return edits.record(.inserted(item), for: item.id)
    }

    private func take(_ id: Item.ID) -> (mark: Int, old: (index: Int, item: Item)?) {
        let old = index(of: id).map { (index: $0, item: items.remove(at: $0)) }
        // The rows after it move up on the server too, so the next page starts one earlier.
        if old != nil, case .offset(let offset) = next { next = .offset(max(offset - 1, 0)) }
        return (edits.record(.removed, for: id), old)
    }
}
