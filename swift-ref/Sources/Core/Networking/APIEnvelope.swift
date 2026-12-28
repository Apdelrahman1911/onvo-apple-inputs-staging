import Foundation

/// Success envelope: `{ "data": T, "meta"?: { cursor?, has_more?, total? } }`.
struct APIEnvelope<T: Decodable>: Decodable {
    let data: T
    let meta: APIMeta?
}

/// Pagination/extra metadata that rides alongside list responses. Note the
/// field-name divergence from `Page<T>` (`cursor` here vs `next_cursor` there).
struct APIMeta: Decodable, Sendable {
    let cursor: String?
    let hasMore: Bool?
    let total: Int?
}

/// Error envelope: `{ "error": { code, message, details? } }`.
struct APIErrorEnvelope: Decodable {
    struct Body: Decodable {
        let code: String
        /// Some refusals, such as those of game rooms, carry only a code.
        let message: String?
        let details: [String: AnyCodable]?
    }
    let error: Body
}

/// The client-facing paginated list shape (`{ items, next_cursor, has_more }`).
/// Decoded with `convertFromSnakeCase`, so `next_cursor` → `nextCursor`.
struct Page<Item: Decodable & Sendable>: Decodable, Sendable {
    let items: [Item]
    let nextCursor: String?
    let hasMore: Bool

    enum CodingKeys: String, CodingKey {
        case items, nextCursor, hasMore
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try c.decodeIfPresent([Item].self, forKey: .items) ?? []
        nextCursor = try c.decodeIfPresent(String.self, forKey: .nextCursor)
        hasMore = try c.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
    }

    init(items: [Item], nextCursor: String? = nil, hasMore: Bool = false) {
        self.items = items
        self.nextCursor = nextCursor
        self.hasMore = hasMore
    }
}

/// Many list endpoints return `data` as a BARE array; pagination then lives in
/// the `meta` envelope. This pairs the decoded array with that meta so callers
/// can keystroke-page either shape uniformly.
struct ArrayPage<Item: Decodable & Sendable>: Sendable {
    let items: [Item]
    let nextCursor: String?
    let hasMore: Bool
}
