import Foundation

/// The server takes ten calls in ten seconds for all of these together, so a screen should
/// not poll them.
struct NotificationsAPI: Sendable {
    let client: APIClient

    /// Reading a page marks its rows as seen on the server. `state` still tells how each one
    /// was before.
    func page(cursor: String? = nil, filter: NotificationFilter = .all, limit: Int = 30) async throws -> NotificationPage {
        try await client.request(.get("notifications", query: [
            "cursor": cursor, "limit": String(limit), "filter": filter == .all ? nil : filter.rawValue,
        ]))
    }

    func source(filter: NotificationFilter = .all) -> PageSource<AppNotification> {
        PageSource { position in
            var start: String?
            if case .cursor(let cursor) = position { start = cursor }
            let page = try await page(cursor: start, filter: filter)
            return ListPage(items: page.items, next: page.hasMore ? page.nextCursor.map(PagePosition.cursor) : nil)
        }
    }

    func readAll() async throws { try await client.send(.post("notifications/read-all")) }
    func read(id: String) async throws { try await client.send(.post("notifications/\(id)/read")) }
    func remove(id: String) async throws { try await client.send(.delete("notifications/\(id)")) }

    /// Stops notifications about one post, message or story: `targetId` of the row.
    func setMuted(_ muted: Bool, targetId: String) async throws {
        struct Body: Encodable { let target_id: Int; let action: String }
        try await client.send(.post("notifications/mute", body: Body(
            target_id: try targetId.wireID(), action: muted ? "mute" : "unmute")))
    }
}
