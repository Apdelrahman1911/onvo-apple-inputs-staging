import Foundation

/// `feed/*` + the home timeline (web `lib/api/timeline.ts`).
struct TimelineAPI: Sendable {
    let client: APIClient

    /// `GET feed/home` — the personalised fan-out feed. Pass `refresh: true`
    /// on pull-to-refresh (only honored on the first page — cursor pages stay
    /// in normal ranking so scroll order is stable). Refresh mode makes
    /// recency dominate and uses `last_activity_at`, so posts that just
    /// received new replies bubble to the top.
    func home(cursor: String? = nil, limit: Int = 20, category: String? = nil, refresh: Bool = false) async throws -> Page<Message> {
        try await client.request(.get("feed/home", query: [
            "cursor": cursor,
            "limit": String(limit),
            "category": category,
            "refresh": refresh ? "true" : nil,
        ]))
    }

    /// `POST feed/seen` — feed item ids scrolled past (fire-and-forget).
    func markSeen(ids: [Int]) async throws {
        guard !ids.isEmpty else { return }
        _ = try await client.send(.post("feed/seen", body: IdsBody(ids: ids)))
    }

    /// `POST feed/events` — batched engagement events (fire-and-forget).
    func recordEvents(_ events: [FeedEvent]) async throws {
        guard !events.isEmpty else { return }
        _ = try await client.send(.post("feed/events", body: EventsBody(events: events)))
    }

    struct FeedEvent: Encodable, Sendable {
        let id: Int
        let type: String        // impression | dwell | open | click
        let dwell_ms: Int?
    }
    private struct IdsBody: Encodable { let ids: [Int] }
    private struct EventsBody: Encodable { let events: [FeedEvent] }
}
