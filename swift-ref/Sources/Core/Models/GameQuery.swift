import Foundation

/// What the Store and the shelves can filter by.
struct GameQuery: Hashable, Sendable {
    enum Mode: String, CaseIterable, Sendable { case all, online, solo }
    /// `standard` is newest in the Store, and last saved or last played on a shelf.
    enum Sort: String, CaseIterable, Sendable { case standard, popular, rating }

    var text = ""
    var category: GameCategory?
    var mode = Mode.all
    var sort = Sort.standard
    /// A username.
    var creator: String?
    /// Only games with a public room that is open now, the busiest first.
    var hasRooms = false

    /// The filter sheet has something to reset. Text and category have controls of their own.
    var isFiltered: Bool { mode != .all || sort != .standard }

    func parameters(limit: Int, offset: Int) -> [String: String?] {
        let text = text.trimmed(to: GameLimits.search)
        return [
            "q": text.isEmpty ? nil : text,
            "category": category?.rawValue,
            "online": mode == .online ? "true" : nil,
            "solo": mode == .solo ? "true" : nil,
            // A shelf keeps its own order only when no sort is sent.
            "sort": sort == .standard ? nil : sort.rawValue,
            "creator": creator,
            "rooms": hasRooms ? "true" : nil,
            "limit": String(limit),
            "offset": String(offset),
        ]
    }
}
