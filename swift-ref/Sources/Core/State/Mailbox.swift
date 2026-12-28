import Foundation

/// Holds what a listener has not read yet, merged into one value.
///
/// A listener that is busy loading gets everything that happened meanwhile as one update,
/// so a burst of events never becomes a burst of requests.
@MainActor
final class Mailbox<Value: Sendable> {
    private let merge: (Value, Value) -> Value
    private var pending: Value?
    private var isClosed = false
    private var waiter: CheckedContinuation<Void, Never>?

    init(merge: @escaping (Value, Value) -> Value) {
        self.merge = merge
    }

    func post(_ value: Value) {
        guard !isClosed else { return }
        pending = pending.map { merge($0, value) } ?? value
        wake()
    }

    func close() {
        isClosed = true
        pending = nil
        wake()
    }

    /// Waits for something to arrive. False once the mailbox is closed.
    func wait() async -> Bool {
        while pending == nil, !isClosed {
            await withCheckedContinuation { waiter = $0 }
        }
        return !isClosed
    }

    func take() -> Value? {
        defer { pending = nil }
        return pending
    }

    private func wake() {
        waiter?.resume()
        waiter = nil
    }
}

/// Hands out the content of a mailbox, neither piece by piece nor too often.
@MainActor
final class PacedMailbox<Value: Sendable> {
    private let mailbox: Mailbox<Value>
    private let collect: Duration
    private let gap: Duration
    private let sleep: Sleep
    private var isFirst = true

    init(mailbox: Mailbox<Value>, collect: Duration, gap: Duration, sleep: @escaping Sleep) {
        self.mailbox = mailbox
        self.collect = collect
        self.gap = gap
        self.sleep = sleep
    }

    /// Nil at the end.
    func next() async -> Value? {
        if !isFirst { try? await sleep(gap) }
        isFirst = false
        guard await mailbox.wait() else { return nil }
        try? await sleep(collect)
        return Task.isCancelled ? nil : mailbox.take()
    }
}
