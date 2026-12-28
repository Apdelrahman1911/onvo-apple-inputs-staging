import Foundation

@MainActor
enum NoticeSource {
    /// How many calls in a row may bring nothing this build can show before the list gives up.
    private nonisolated static let emptyPages = 2

    /// Pages of one filter. The first page of everything also opens without a connection.
    static func pages(_ filter: NotificationFilter, api: OnvoAPI, queue: NoticeQueue) -> PageSource<AppNotification> {
        let client = api.client
        return PageSource(
            cached: {
                guard filter == .all else { return nil }
                return await client.cached(endpoint(filter, cursor: nil), as: NotificationPage.self).map(ListPage.init)
            },
            load: { position in
                var cursor: String?
                if case .cursor(let value) = position { cursor = value }
                var page = ListPage<AppNotification>(items: [])
                for _ in 0...emptyPages {
                    let start = cursor
                    let answer = try await queue.read { try await client.reading(endpoint(filter, cursor: start), as: NotificationPage.self) }
                    page = ListPage(answer.value).saved(after: answer.failure)
                    // Kinds from a newer server are left out, which can empty a page that others follow.
                    guard page.items.isEmpty, case .cursor(let next) = page.next else { break }
                    cursor = next
                }
                return page
            })
    }

    private nonisolated static func endpoint(_ filter: NotificationFilter, cursor: String?) -> Endpoint {
        .get("notifications", query: ["cursor": cursor, "limit": "30", "filter": filter == .all ? nil : filter.rawValue],
             cache: filter == .all && cursor == nil)
    }
}

private extension ListPage where Item == AppNotification {
    init(_ page: NotificationPage) {
        self.init(items: page.items, next: page.hasMore ? page.nextCursor.map(PagePosition.cursor) : nil)
    }
}
