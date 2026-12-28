import Foundation

/// Messages from the page, in the order they were sent. It takes them from any thread and
/// limits what a page can make the app remember before anything is parsed.
final class PageInbox: Sendable {
    /// The relay in the page answers for anything above 256 Ki characters. This is the most
    /// UTF-8 bytes it can let through.
    static let maxMessageBytes = 3 * 256 * 1024
    static let maxWaitingBytes = 4 * maxMessageBytes
    static let maxWaiting = 2048

    struct Message: Sendable {
        let text: String
        /// The player touched the game right before this.
        let gesture: Bool
        /// The page that sent it.
        let page: Int
    }

    private struct State {
        var page = 0
        var count = 0
        var bytes = 0
    }

    /// Made for one consumer, which calls `took(_:)` for each message.
    let messages: AsyncStream<Message>
    private let output: AsyncStream<Message>.Continuation
    private let state = Locked(State())

    init() {
        (messages, output) = AsyncStream.makeStream()
    }

    func add(_ text: String, gesture: Bool) {
        let size = text.utf8.count
        guard size <= Self.maxMessageBytes else { return }
        // Added under the lock, so the order is the order of the calls.
        state.withLock { state in
            guard state.count < Self.maxWaiting, state.bytes + size <= Self.maxWaitingBytes else { return }
            state.count += 1
            state.bytes += size
            output.yield(Message(text: text, gesture: gesture, page: state.page))
        }
    }

    func took(_ message: Message) {
        state.withLock {
            $0.count -= 1
            $0.bytes -= message.text.utf8.count
        }
    }

    /// Whatever arrived so far belongs to the page before. Returns the number of the next one.
    func startPage() -> Int {
        state.withLock {
            $0.page += 1
            return $0.page
        }
    }

    func finish() { output.finish() }
}
