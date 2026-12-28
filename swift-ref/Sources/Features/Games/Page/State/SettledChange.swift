import Foundation

/// Something a person switches back and forth, such as a like, a vote or Follow.
///
/// The screen shows every tap at once. The server hears only of the state that is left after a
/// short pause, one request at a time, and nothing when that is what it already has. The API
/// allows 120 changes an hour, which quick fingers would use up otherwise.
@MainActor
final class SettledChange<Value: Equatable & Sendable> {
    /// What the server has.
    private(set) var confirmed: Value
    /// What the person wants, and the screen shows.
    private(set) var wanted: Value
    var isBusy: Bool { task != nil }

    private let pause: Duration
    private let sleep: Sleep
    private let send: (Value) async throws -> Void
    /// Gets the last confirmed value, which is what the screen has to show again.
    private let failed: (Value, any Error) -> Void
    private var taps = 0
    private var task: Task<Void, Never>?

    init(_ value: Value, pause: Duration = .milliseconds(300), sleep: @escaping Sleep = Pause.real,
         send: @escaping (Value) async throws -> Void, failed: @escaping (Value, any Error) -> Void) {
        confirmed = value
        wanted = value
        self.pause = pause
        self.sleep = sleep
        self.send = send
        self.failed = failed
    }

    func change(to value: Value) {
        wanted = value
        taps += 1
        // The task keeps this object alive, so leaving the screen does not lose the change.
        if task == nil { task = Task { await self.settle() } }
    }

    /// Waits until everything is sent or taken back.
    func finish() async { await task?.value }

    private func settle() async {
        defer { task = nil }
        while wanted != confirmed {
            var seen: Int
            repeat {
                seen = taps
                try? await sleep(pause)
            } while seen != taps
            let value = wanted
            guard value != confirmed else { return }
            do {
                try await send(value)
                confirmed = value
            } catch {
                // After another tap the failure is about a state nobody wants any more.
                guard seen == taps else { continue }
                wanted = confirmed
                failed(confirmed, error)
            }
        }
    }
}
