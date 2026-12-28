import Foundation

/// Changes made on the device that a slower response must not undo.
///
/// Every request remembers when it started. A change that was not yet confirmed at that
/// moment wins over the response. A change confirmed earlier is already part of it.
struct PagedEdits<Item: Identifiable> {
    enum Change {
        case replaced(Item)
        case inserted(Item)
        case removed
    }

    private struct Edit {
        /// When it was made. Tells a newer change of the same row from this one.
        let madeAt: Int
        let change: Change
        /// Nil while the request that confirms it is running.
        var confirmedAt: Int?
    }

    private var edits: [Item.ID: Edit] = [:]
    /// Start times of the page requests in flight.
    private var requests: Set<Int> = []
    /// Counts events. Only their order matters.
    private var clock = 0

    private mutating func tick() -> Int {
        clock += 1
        return clock
    }

    // MARK: Page requests

    mutating func beginRequest() -> Int {
        let start = tick()
        requests.insert(start)
        return start
    }

    mutating func endRequest(_ start: Int) {
        requests.remove(start)
        forgetSettled()
    }

    // MARK: Changes

    /// Returns a mark for `confirm` and `undo`.
    mutating func record(_ change: Change, for id: Item.ID) -> Int {
        let now = tick()
        edits[id] = Edit(madeAt: now, change: change)
        return now
    }

    mutating func confirm(_ id: Item.ID, _ mark: Int) {
        guard edits[id]?.madeAt == mark else { return }
        let now = tick()
        edits[id]?.confirmedAt = now
        forgetSettled()
    }

    /// False when a newer change of the same row replaced this one, which then stays.
    mutating func undo(_ id: Item.ID, _ mark: Int) -> Bool {
        guard edits[id]?.madeAt == mark else { return false }
        edits[id] = nil
        return true
    }

    // MARK: Responses

    /// Rows of a response that started at `start`, with the changes it could not know.
    func applied(to rows: [Item], since start: Int) -> [Item] {
        rows.compactMap { row in
            switch pending(row.id, since: start) {
            case .replaced(let item), .inserted(let item): item
            case .removed: nil
            case nil: row
            }
        }
    }

    func isInserted(_ id: Item.ID, since start: Int) -> Bool {
        if case .inserted = pending(id, since: start) { return true }
        return false
    }

    private func pending(_ id: Item.ID, since start: Int) -> Change? {
        guard let edit = edits[id] else { return nil }
        if let confirmedAt = edit.confirmedAt, confirmedAt < start { return nil }
        return edit.change
    }

    /// A confirmed change matters only to requests that started before it.
    private mutating func forgetSettled() {
        let oldest = requests.min() ?? .max
        edits = edits.filter { _, edit in edit.confirmedAt.map { $0 > oldest } ?? true }
    }
}
