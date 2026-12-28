import Foundation

/// The pages of one ranking of "For you". `feed/home` has two answers that a plain pager
/// misreads: an empty page that still has a next cursor, and an expired cursor, which looks
/// exactly like the end of the feed.
actor HomeFeedSource {
    typealias Fetch = @Sendable (_ cursor: String?, _ refresh: Bool) async throws -> Page<Message>

    private let fetch: Fetch
    private var delivered: Set<String> = []

    init(fetch: @escaping Fetch) { self.fetch = fetch }

    func first(refresh: Bool) async throws -> Page<Message> {
        let page = try await filled(try await fetch(nil, refresh))
        delivered = []
        return deliver(page)
    }

    /// Throws without changing anything, so the same cursor can be tried again.
    func next(after cursor: String) async throws -> Page<Message> {
        let page = try await filled(try await fetch(cursor, false))
        if !page.items.isEmpty || page.hasMore { return deliver(page) }

        // Ended or expired. Start a new ranking and continue with what was not shown yet.
        // Every page that is returned brings something new, so this can not go in circles.
        var restart = try await filled(try await fetch(nil, false))
        for _ in 0..<3 {
            if restart.items.contains(where: { !delivered.contains(Self.key($0)) }) { return deliver(restart) }
            guard restart.hasMore, let cursor = restart.nextCursor else { break }
            restart = try await filled(try await fetch(cursor, false))
        }
        return Page(items: [], nextCursor: nil, hasMore: false)
    }

    /// The server may have filtered a whole page. Its cursor still moves forward.
    private func filled(_ page: Page<Message>) async throws -> Page<Message> {
        var page = page
        var tries = 0
        while page.items.isEmpty, page.hasMore, let cursor = page.nextCursor, tries < 5 {
            tries += 1
            page = try await fetch(cursor, false)
        }
        return page
    }

    private func deliver(_ page: Page<Message>) -> Page<Message> {
        // A repost and its original are the same post. The first one stays.
        let items = page.items.filter { delivered.insert(Self.key($0)).inserted }
        return Page(items: items, nextCursor: page.nextCursor, hasMore: page.hasMore)
    }

    private static func key(_ message: Message) -> String { message.postId ?? message.id }
}

extension HomeFeedSource {
    /// This ranking for a `PagedList`. The list starts with `page` instead of asking again.
    nonisolated func pages(startingWith page: Page<Message>? = nil,
                           cached: @escaping @Sendable () async -> ListPage<Message>? = { nil }) -> PageSource<Message> {
        let ready = Once(page)
        return PageSource(cached: cached) { position in
            if case .cursor(let cursor) = position { return ListPage(try await self.next(after: cursor)) }
            if let page = await ready.take() { return ListPage(page) }
            return ListPage(try await self.first(refresh: false))
        }
    }

    private actor Once {
        private var page: Page<Message>?
        init(_ page: Page<Message>?) { self.page = page }
        func take() -> Page<Message>? {
            defer { page = nil }
            return page
        }
    }
}

extension PageSource {
    /// Tries a following page again before the reader hears of it: once after ten seconds when
    /// the server is counting requests, and twice shortly after it was too busy. The position
    /// stays the same, so nothing is skipped or repeated.
    func patient(_ sleep: @escaping Sleep = Pause.real) -> PageSource {
        PageSource(cached: cached) { [load] position in
            guard position != nil else { return try await load(nil) }
            var pauses: [Int: [Duration]] = [429: [.seconds(10)], 503: [.seconds(1), .seconds(3)]]
            while true {
                do {
                    return try await load(position)
                } catch let error as APIError {
                    guard let pause = pauses[error.httpStatus]?.first else { throw error }
                    pauses[error.httpStatus]?.removeFirst()
                    try await sleep(pause)
                }
            }
        }
    }
}
