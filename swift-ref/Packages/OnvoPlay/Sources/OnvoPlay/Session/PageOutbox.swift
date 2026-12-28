import Foundation

/// Messages for the page. While the page sleeps it keeps what the game needs to catch up:
/// the newest of everything that replaces itself, and the rest in order up to a limit.
final class PageOutbox: Sendable {
    /// For what the room says, and again for answers.
    static let maxHeldBytes = 256 * 1024

    enum Kind: Hashable {
        case view
        /// Viewport, sound, camera direction or graphics.
        case setting(String)
        /// An event or a data notice from the room. Each one counts.
        case news
        /// The answer to a command. The page only has a few open, and waits for them.
        case answer
        /// A signal or a sync of one sender. Only the newest matters.
        case motion(from: String, name: String?)
        case focus

        var replacesItself: Bool { self != .news && self != .answer }

        /// The order after a pause: the state first, then what happened, then where everybody
        /// is, and only then does the game take up play again.
        var rank: Int {
            switch self {
            case .view: 0
            case .setting: 1
            case .news, .answer: 2
            case .motion: 3
            case .focus: 4
            }
        }

        var isFromRoom: Bool {
            switch self {
            case .news, .motion: true
            case .view, .setting, .answer, .focus: false
            }
        }
    }

    private struct Entry {
        let kind: Kind
        let text: String
    }

    private struct State {
        var entries: [Entry] = []
        var isSuspended = false
        var isFinished = false
        var waiter: CheckedContinuation<String?, Never>?

        mutating func condense() {
            var seen: Set<Kind> = []
            entries = entries.reversed().filter { !$0.kind.replacesItself || seen.insert($0.kind).inserted }.reversed()
        }

        /// The oldest goes first. The view has the result of most news. Answers have a budget of
        /// their own, so that a busy room cannot push them out. Only a page that goes on asking
        /// in its sleep reaches that one, and its commands time out.
        mutating func trim() {
            trim { $0.isFromRoom }
            trim { $0 == .answer }
        }

        private mutating func trim(_ isLimited: (Kind) -> Bool) {
            var held = entries.reduce(0) { $0 + (isLimited($1.kind) ? $1.text.utf8.count : 0) }
            guard held > PageOutbox.maxHeldBytes else { return }
            entries.removeAll { entry in
                guard held > PageOutbox.maxHeldBytes, isLimited(entry.kind) else { return false }
                held -= entry.text.utf8.count
                return true
            }
        }

        mutating func sort() {
            entries = entries.enumerated()
                .sorted { ($0.element.kind.rank, $0.offset) < ($1.element.kind.rank, $1.offset) }
                .map(\.element)
        }

        /// The next message and the consumer who waits for it, when both are there.
        mutating func delivery() -> Delivery? {
            guard let waiter else { return nil }
            var text: String?
            if !isFinished {
                guard !isSuspended, !entries.isEmpty else { return nil }
                text = entries.removeFirst().text
            }
            self.waiter = nil
            return Delivery(waiter: waiter, text: text)
        }
    }

    private struct Delivery {
        let waiter: CheckedContinuation<String?, Never>
        let text: String?
    }

    private let state = Locked(State())

    /// Wakes the consumer only after the lock is open again. Cancelling a task holds a lock of the
    /// runtime while it calls `finish()`, and waking a task needs that same one: inside of ours,
    /// the two would wait for each other for ever.
    private func change(_ body: (inout State) -> Void) {
        let delivery = state.withLock { state -> Delivery? in
            body(&state)
            return state.delivery()
        }
        if let delivery { delivery.waiter.resume(returning: delivery.text) }
    }

    /// For one consumer. Ends with `finish()` or when the consumer is cancelled.
    func messages() -> AsyncStream<String> {
        AsyncStream(unfolding: { await self.next() }, onCancel: { self.finish() })
    }

    private func next() async -> String? {
        await withCheckedContinuation { continuation in
            change { $0.waiter = continuation }
        }
    }

    func add(_ kind: Kind, _ text: String) {
        change {
            guard !$0.isFinished else { return }
            if $0.isSuspended, kind.replacesItself { $0.entries.removeAll { $0.kind == kind } }
            $0.entries.append(Entry(kind: kind, text: text))
            if $0.isSuspended { $0.trim() }
        }
    }

    func setSuspended(_ suspended: Bool) {
        change {
            guard suspended != $0.isSuspended else { return }
            $0.isSuspended = suspended
            if suspended {
                $0.condense()
                $0.trim()
            } else {
                $0.sort()
            }
        }
    }

    /// A sleeping page never needs to hear what happened in a room that is gone. A page that is
    /// awake gets everything in order, as in the browser.
    func forgetRoom() {
        state.withLock { if $0.isSuspended { $0.entries.removeAll { $0.kind.isFromRoom } } }
    }

    /// Nothing that was meant for one page may reach the next.
    func clear() {
        state.withLock { $0.entries = [] }
    }

    func finish() {
        change {
            $0.isFinished = true
            $0.entries = []
        }
    }
}
