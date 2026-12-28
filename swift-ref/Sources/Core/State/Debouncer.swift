import Foundation

/// Waits for a pause before it does the newest thing it was asked for, such as a search
/// while somebody types. Work that was still waiting or running for an older call is cancelled.
@MainActor
final class Debouncer {
    private let delay: Duration
    private let sleep: Sleep
    private var task: Task<Void, Never>?

    init(delay: Duration = .milliseconds(300), sleep: @escaping Sleep = Pause.real) {
        self.delay = delay
        self.sleep = sleep
    }

    func callAsFunction(_ work: @escaping @MainActor () async -> Void) {
        task?.cancel()
        task = Task { [delay, sleep] in
            guard (try? await sleep(delay)) != nil, !Task.isCancelled else { return }
            await work()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
