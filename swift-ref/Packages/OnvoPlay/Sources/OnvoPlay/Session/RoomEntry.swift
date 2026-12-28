/// One try to enter a room. The service reports progress from its own threads, so whether
/// anybody still waits for it is kept behind a lock.
final class RoomEntry: Sendable {
    private struct State {
        var isActive = true
        var work: Task<any RoomLink, any Error>?
    }

    private let state = Locked(State())

    var isActive: Bool { state.withLock { $0.isActive } }

    /// Runs the call to the service. `cancel()` and cancelling the caller both stop it.
    func run(_ call: @escaping @Sendable () async throws -> any RoomLink) async throws -> any RoomLink {
        let work = Task { try await call() }
        let isActive = state.withLock {
            $0.work = work
            return $0.isActive
        }
        if !isActive { work.cancel() }
        return try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
    }

    func cancel() {
        state.withLock {
            $0.isActive = false
            return $0.work
        }?.cancel()
    }
}
