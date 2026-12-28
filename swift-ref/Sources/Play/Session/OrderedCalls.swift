import Foundation

/// Runs calls to an actor one after another, in the order the main actor made them.
/// Separate tasks could overtake each other, and "focus off, focus on" must not swap.
@MainActor
final class OrderedCalls {
    typealias Call = @Sendable () async -> Void

    private let queue: AsyncStream<Call>.Continuation

    init() {
        let (calls, queue) = AsyncStream<Call>.makeStream()
        self.queue = queue
        Task { for await call in calls { await call() } }
    }

    /// What is already waiting still runs.
    deinit { queue.finish() }

    func add(_ call: @escaping Call) { queue.yield(call) }
}
