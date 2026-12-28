/// The budget of one socket for signals and paced movement. A renderer at 120 Hz never
/// floods the room, and only the latest value of a stream waits for its turn.
/// Mirrors `move` and `pace` in packages/onvo/src/index.ts.
struct SignalPacer {
    struct Item: Equatable {
        let name: String
        let data: RawJSON
        /// The group it is meant for.
        let scope: String?
        /// Movement in 32 bits, sent at the room's rate.
        let isCompact: Bool

        fileprivate func isSameStream(as other: Item) -> Bool { name == other.name && scope == other.scope }
    }

    enum Decision: Equatable {
        case send(Item)
        /// It waits for the timer. A newer value of the same stream replaces it.
        case queued
        /// Four other streams are waiting already.
        case dropped
    }

    private static let maxQueued = 4
    private static let maxRawCredits = 30.0
    private static let rawPerSecond = 30.0

    private var queue: [Item] = []
    private var credits = 1.0
    private var lastPace: Duration?
    private var rawCredits = maxRawCredits
    private var lastRefill = Duration.zero
    /// When to call `next`. Nil while nothing waits.
    private(set) var wait: Duration?

    /// - Parameter rate: movement updates a second that this seat may send.
    mutating func offer(_ item: Item, now: Duration, rate: Double) -> Decision {
        // Short bursts of plain signals go out at once.
        if !item.isCompact, queue.isEmpty {
            refill(now)
            if rawCredits >= 1 {
                rawCredits -= 1
                return .send(item)
            }
        }
        if queue.isEmpty {
            earn(now, rate)
            if spend() { return .send(item) }
        }
        if let place = queue.firstIndex(where: { $0.isSameStream(as: item) }) {
            queue[place] = item
        } else if queue.count < Self.maxQueued {
            queue.append(item)
        } else {
            return .dropped
        }
        if wait == nil { schedule(rate) }
        return .queued
    }

    /// The timer fired: the item whose turn it is, if there is credit for one.
    mutating func next(now: Duration, rate: Double) -> Item? {
        wait = nil
        earn(now, rate)
        let item = !queue.isEmpty && spend() ? queue.removeFirst() : nil
        if !queue.isEmpty { schedule(rate) }
        return item
    }

    private mutating func refill(_ now: Duration) {
        rawCredits = min(Self.maxRawCredits, rawCredits + (now - lastRefill).inMilliseconds / 1000 * Self.rawPerSecond)
        lastRefill = now
    }

    private mutating func earn(_ now: Duration, _ rate: Double) {
        refill(now)
        // One interval may be saved up, so a late frame does not delay every following pose.
        credits = lastPace.map { min(2, credits + (now - $0).inMilliseconds * rate / 1000) } ?? 1
        lastPace = now
    }

    private mutating func spend() -> Bool {
        guard credits >= 1, rawCredits >= 1 else { return false }
        credits -= 1
        rawCredits -= 1
        return true
    }

    private mutating func schedule(_ rate: Double) {
        let milliseconds = max((1 - credits) * 1000 / rate, (1 - rawCredits) * 1000 / Self.rawPerSecond)
        wait = .milliseconds(Int(max(1, milliseconds.rounded(.up))))
    }
}

extension RoomSnapshot {
    /// The room's budget is shared by everybody who plays. Old servers do not send one.
    var signalRate: Double {
        guard let rates else { return 15 }
        // A rate of zero would never let the queue move again.
        return max(0.1, min(rates.playerHz, rates.roomHz / Double(max(1, listing.playing))))
    }
}
