import Foundation

/// The way of all notification requests to the server.
///
/// The server takes ten calls in ten seconds, reads and changes together. Twelve quick swipes
/// would lose two of them, so changes go out one at a time and never more than eight calls in
/// ten seconds. A refused call waits and goes again: reading and removing twice does no harm.
@MainActor
final class NoticeQueue {
    enum Job: Hashable {
        case read(String), readAll, remove(String), mute(String)

        /// Whether this one does the work of an older one that still waits.
        func covers(_ old: Job) -> Bool {
            switch (self, old) {
            case (.readAll, .read): true
            case (.remove(let id), .read(let old)): id == old
            default: self == old
            }
        }
    }

    enum Rules {
        static let window = Duration.seconds(10)
        static let calls = 8
        static let attempts = 5
    }

    private struct Entry {
        let job: Job
        let send: @MainActor () async throws -> Void
        /// Everybody who waits for the answer, with the callers of the jobs it covers.
        var callers: [CheckedContinuation<Void, any Error>]
    }

    private var waiting: [Entry] = []
    private var worker: Task<Void, Never>?
    private var started: [Duration] = []
    private var pausedUntil = Duration.zero
    private let sleep: Sleep
    private let now: @MainActor () -> Duration

    init(sleep: @escaping Sleep = Pause.real, now: (@MainActor () -> Duration)? = nil) {
        self.sleep = sleep
        let start = ContinuousClock.now
        self.now = now ?? { ContinuousClock.now - start }
    }

    /// Returns when the server has taken the change, also if the screen is gone by then.
    func change(_ job: Job, _ send: @escaping @MainActor () async throws -> Void) async throws {
        try await withCheckedThrowingContinuation { caller in
            let covered = waiting.filter { job.covers($0.job) }.flatMap(\.callers)
            waiting.removeAll { job.covers($0.job) }
            waiting.append(Entry(job: job, send: send, callers: covered + [caller]))
            if worker == nil { worker = Task { await work() } }
        }
    }

    /// A read does not wait for the changes before it, only for its turn.
    func read<Value: Sendable>(_ load: @Sendable () async throws -> Value) async throws -> Value {
        try await attempt(load)
    }

    private func work() async {
        while !waiting.isEmpty {
            let entry = waiting.removeFirst()
            let result: Result<Void, any Error>
            do { result = .success(try await attempt(entry.send)) } catch { result = .failure(error) }
            entry.callers.forEach { $0.resume(with: result) }
        }
        worker = nil
    }

    private func attempt<Value>(_ call: () async throws -> Value) async throws -> Value {
        var attempts = 1
        while true {
            try await turn()
            do {
                return try await call()
            } catch let error as APIError where error.httpStatus == 429 && attempts < Rules.attempts {
                attempts += 1
                pausedUntil = now() + Rules.window
            }
        }
    }

    private func turn() async throws {
        while true {
            let now = now()
            started.removeAll { now - $0 >= Rules.window }
            let free = started.count < Rules.calls ? now : started[0] + Rules.window
            let next = max(free, pausedUntil)
            guard next > now else { return started.append(now) }
            try await sleep(next - now)
        }
    }
}
