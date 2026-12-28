import Foundation

/// Tells the server which stories were seen: each one once, the newest first, and only as fast
/// as `StoryRequests` allows.
@MainActor
final class StoryViews {
    private struct Waiting { let id: String; let end: Date? }

    private let requests: StoryRequests
    private let sleep: Sleep
    private let now: () -> Date
    private let send: (String) async throws -> Void
    private let isGone: (String) -> Void
    private var waiting: [Waiting] = []
    private var known: Set<String> = []
    private var task: Task<Void, Never>?

    /// - Parameter isGone: the server does not have this story any more.
    init(requests: StoryRequests, sleep: @escaping Sleep, now: @escaping () -> Date,
         send: @escaping (String) async throws -> Void, isGone: @escaping (String) -> Void) {
        self.requests = requests
        self.sleep = sleep
        self.now = now
        self.send = send
        self.isGone = isGone
    }

    var isIdle: Bool { task == nil }

    func add(_ story: Story) {
        guard known.insert(story.id).inserted else { return }
        waiting.append(Waiting(id: story.id, end: story.expiresAt))
        guard task == nil else { return }
        // Between two views nothing holds this object: after signing out the rest is for nobody.
        task = Task { [weak self] in
            while await self?.sendNext() == true {}
            self?.task = nil
        }
    }

    /// For the moment in which the app is left.
    func finish() async { await task?.value }

    func stop() {
        waiting = []
        task?.cancel()
    }

    /// False when nothing is left.
    private func sendNext() async -> Bool {
        guard newest() != nil else { return false }
        var story: Waiting?
        do {
            try await requests.quiet {
                // The newest one when its turn comes, which may be a later one than now.
                guard let next = newest() else { return }
                story = next
                waiting.removeAll { $0.id == next.id }
                try await send(next.id)
            }
        } catch {
            let status = (error as? APIError)?.httpStatus
            guard let story else { return !(error is CancellationError) }
            if status == 404 { isGone(story.id) }
            // It still counts when the network is back or the server has time again.
            if status == 0 || status == 429 { waiting.insert(story, at: 0) }
            if status == 0 { try? await sleep(.seconds(10)) }
        }
        return true
    }

    private func newest() -> Waiting? {
        waiting.removeAll { $0.end.map { $0 <= now() } ?? false }
        return waiting.last
    }
}
