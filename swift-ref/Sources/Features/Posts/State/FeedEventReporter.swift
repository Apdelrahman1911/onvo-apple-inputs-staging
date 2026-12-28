import Foundation

/// Tells the server what this person really looked at. One impression keeps a post away from
/// Home for five days, so only cards that were truly visible are reported. One per login.
actor FeedEventReporter {
    typealias Send = @Sendable ([FeedEvent]) async throws -> Void

    private let send: Send
    private let wait: Duration
    private var queue: [FeedEvent] = []
    private var seen: Set<Int> = []
    private var order: [Int] = []
    private var timer: Task<Void, Never>?
    private var isOver = false

    init(wait: Duration = .milliseconds(1500), send: @escaping Send) {
        self.wait = wait
        self.send = send
    }

    /// Counted once per message and login.
    func impression(_ messageID: String) {
        guard let id = Int(messageID), seen.insert(id).inserted else { return }
        order.append(id)
        if order.count > 2048 { seen.remove(order.removeFirst()) }
        add(FeedEvent(id: id, type: .impression))
    }

    /// The card left the screen, or the person did. Less than a second is not reading.
    func dwell(_ messageID: String, milliseconds: Int) {
        guard let id = Int(messageID), milliseconds >= 1000 else { return }
        add(FeedEvent(id: id, type: .dwell, dwell_ms: min(milliseconds, 600_000)))
    }

    /// The thread is on screen and its post is loaded.
    func open(_ messageID: String) {
        guard let id = Int(messageID) else { return }
        add(FeedEvent(id: id, type: .open))
    }

    /// Sends what is waiting, also when the app leaves the foreground.
    func flush() async {
        timer?.cancel()
        timer = nil
        await deliver()
    }

    /// The person signed out. What is left is dropped, because it would count for the next one.
    func end() {
        isOver = true
        queue = []
        timer?.cancel()
        timer = nil
    }

    private func add(_ event: FeedEvent) {
        guard !isOver else { return }
        queue.append(event)
        if queue.count >= 25 {
            Task { await flush() }
        } else if timer == nil {
            timer = Task { [wait] in
                try? await Task.sleep(for: wait)
                if !Task.isCancelled { await fire() }
            }
        }
    }

    /// The timer must not cancel itself: the request would inherit the cancellation.
    private func fire() async {
        timer = nil
        await deliver()
    }

    private func deliver() async {
        guard !queue.isEmpty else { return }
        let batch = queue
        queue = []
        do {
            try await send(batch)
        } catch {
            // The server may have stored the batch, so it is never sent again.
            // Its cards may be observed once more.
            let lost = Set(batch.filter { $0.type == .impression }.map(\.id))
            seen.subtract(lost)
            order.removeAll(where: lost.contains)
        }
    }
}
