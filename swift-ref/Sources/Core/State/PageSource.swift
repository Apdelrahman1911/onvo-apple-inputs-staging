import Foundation

/// Where a page starts. The first page has no position.
enum PagePosition: Hashable, Sendable {
    case cursor(String)
    /// Counts rows of the server, not rows on screen.
    case offset(Int)
}

/// One page as the server sent it.
struct ListPage<Item: Sendable>: Sendable {
    var items: [Item]
    /// The start of the following page. Nil at the end of the list.
    var next: PagePosition?
    /// Why the server could not be asked. The rows are those of the last visit then.
    private(set) var failure: APIError?

    init(items: [Item], next: PagePosition? = nil) {
        self.items = items
        self.next = next
    }

    func saved(after failure: APIError?) -> ListPage {
        var page = self
        page.failure = failure
        return page
    }
}

/// Where the rows of a `PagedList` come from.
struct PageSource<Item: Sendable>: Sendable {
    let load: @Sendable (PagePosition?) async throws -> ListPage<Item>
    /// The first page as it was the last time, shown until the network answers.
    let cached: @Sendable () async -> ListPage<Item>?

    init(cached: @escaping @Sendable () async -> ListPage<Item>? = { nil },
         load: @escaping @Sendable (PagePosition?) async throws -> ListPage<Item>) {
        self.load = load
        self.cached = cached
    }
}

extension PageSource where Item: Decodable {
    /// A route that takes `offset` and answers `{items, has_more}`.
    /// The first page comes from the offline cache when its endpoint allows that.
    static func offset(_ client: APIClient, _ endpoint: @escaping @Sendable (_ offset: Int) -> Endpoint) -> PageSource {
        PageSource(
            cached: { await client.cached(endpoint(0), as: Page<Item>.self).map { ListPage($0, from: 0) } },
            load: { position in
                var start = 0
                if case .offset(let offset) = position { start = offset }
                let answer = try await client.reading(endpoint(start), as: Page<Item>.self)
                return ListPage(answer.value, from: start).saved(after: answer.failure)
            }
        )
    }

    /// A route that takes `cursor` and answers `{items, next_cursor, has_more}`.
    static func cursor(_ client: APIClient, _ endpoint: @escaping @Sendable (_ cursor: String?) -> Endpoint) -> PageSource {
        PageSource(
            cached: { await client.cached(endpoint(nil), as: Page<Item>.self).map(ListPage.init) },
            load: { position in
                var start: String?
                if case .cursor(let cursor) = position { start = cursor }
                let answer = try await client.reading(endpoint(start), as: Page<Item>.self)
                return ListPage(answer.value).saved(after: answer.failure)
            }
        )
    }
}

extension ListPage where Item: Decodable {
    init(_ page: Page<Item>) {
        self.init(items: page.items, next: page.hasMore ? page.nextCursor.map(PagePosition.cursor) : nil)
    }

    /// `from` is the offset that was asked for.
    init(_ page: Page<Item>, from offset: Int) {
        self.init(items: page.items, next: page.hasMore ? .offset(offset + page.items.count) : nil)
    }
}
