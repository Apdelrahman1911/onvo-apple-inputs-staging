import Foundation

/// A least-recently-used store with a cost limit. `NSCache` is not used because it empties
/// itself when the app goes to the background, and every visible picture would blink on return.
struct CostCache<Key: Hashable, Value> {
    private struct Entry {
        let value: Value
        let cost: Int
        var lastUse: UInt64
    }

    let limit: Int
    private(set) var totalCost = 0
    private var entries: [Key: Entry] = [:]
    private var clock: UInt64 = 0

    init(limit: Int) { self.limit = limit }

    mutating func value(for key: Key) -> Value? {
        guard let value = entries[key]?.value else { return nil }
        clock += 1
        entries[key]?.lastUse = clock
        return value
    }

    mutating func insert(_ value: Value, for key: Key, cost: Int) {
        remove(key)
        clock += 1
        entries[key] = Entry(value: value, cost: cost, lastUse: clock)
        totalCost += cost
        // Making some room at once keeps the sort below rare.
        if totalCost > limit { trim(to: limit / 5 * 4) }
    }

    mutating func remove(_ key: Key) {
        if let old = entries.removeValue(forKey: key) { totalCost -= old.cost }
    }

    /// Drops the entries that were used longest ago.
    mutating func trim(to cost: Int) {
        guard totalCost > cost else { return }
        for (key, _) in entries.sorted(by: { $0.value.lastUse < $1.value.lastUse }) {
            guard totalCost > cost else { return }
            remove(key)
        }
    }
}
