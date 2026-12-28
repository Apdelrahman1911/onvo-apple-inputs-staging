import Foundation

/// Lists of people, posts and messages. A row that can not be read costs its own place in the
/// list, never the whole page.
extension APIClient {
    /// `{ items, next_cursor, has_more }`.
    func page<Item: Decodable & Sendable>(_ endpoint: Endpoint, of type: Item.Type = Item.self) async throws -> Page<Item> {
        Page(readable: try await request(endpoint, as: Page<Readable<Item>>.self))
    }

    /// A bare array with the cursor in `meta`.
    func array<Item: Decodable & Sendable>(_ endpoint: Endpoint, of type: Item.Type = Item.self) async throws -> ArrayPage<Item> {
        ArrayPage(readable: try await reading(endpoint, as: [Readable<Item>].self))
    }

    /// The same, but never the answer of last time. Without a connection it throws.
    func freshArray<Item: Decodable & Sendable>(_ endpoint: Endpoint, of type: Item.Type = Item.self) async throws -> ArrayPage<Item> {
        let answer = try await reading(endpoint, as: [Readable<Item>].self)
        if let failure = answer.failure { throw failure }
        return ArrayPage(readable: answer)
    }
}

private extension ArrayPage {
    init(readable answer: Reading<[Readable<Item>]>) {
        self.init(items: answer.value.compactMap(\.value), nextCursor: answer.meta?.cursor, hasMore: answer.meta?.hasMore ?? false)
    }
}

private extension Page {
    init(readable page: Page<Readable<Item>>) {
        self.init(items: page.items.compactMap(\.value), nextCursor: page.nextCursor, hasMore: page.hasMore)
    }
}

extension PageSource where Item: Decodable {
    /// Like `cursor`, with the same care for unreadable rows as the lists here.
    static func pages(_ client: APIClient, _ endpoint: @escaping @Sendable (_ cursor: String?) -> Endpoint) -> PageSource {
        PageSource(
            cached: {
                await client.cached(endpoint(nil), as: Page<Readable<Item>>.self).map { ListPage(Page(readable: $0)) }
            },
            load: { position in
                var start: String?
                if case .cursor(let cursor) = position { start = cursor }
                let answer = try await client.reading(endpoint(start), as: Page<Readable<Item>>.self)
                return ListPage(Page(readable: answer.value)).saved(after: answer.failure)
            }
        )
    }

    /// The rows of a bare array.
    static func arrays(_ load: @escaping @Sendable (_ cursor: String?) async throws -> ArrayPage<Item>) -> PageSource {
        PageSource { position in
            var start: String?
            if case .cursor(let cursor) = position { start = cursor }
            let page = try await load(start)
            return ListPage(items: page.items, next: page.hasMore ? page.nextCursor.map(PagePosition.cursor) : nil)
        }
    }
}
