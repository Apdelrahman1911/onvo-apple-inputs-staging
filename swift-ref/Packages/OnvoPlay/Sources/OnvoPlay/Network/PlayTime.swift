import Foundation

/// The clock and the dice behind every deadline and backoff, so that tests own both.
protocol PlayTime: Sendable {
    /// Time since an arbitrary start. It goes on while the device sleeps.
    func now() -> Duration
    /// Throws when the task is cancelled.
    func sleep(for duration: Duration) async throws
    /// From 0 up to 1.
    func random() -> Double
}

struct SystemTime: PlayTime {
    private let start = ContinuousClock.now

    func now() -> Duration { ContinuousClock.now - start }
    func sleep(for duration: Duration) async throws { try await Task.sleep(for: duration, clock: .continuous) }
    func random() -> Double { .random(in: 0..<1) }
}

extension Duration {
    /// Milliseconds as they come from the service. Anything that is not a sane number is nil.
    init?(milliseconds value: Double?) {
        guard let value, value.isFinite, abs(value) < 1e12 else { return nil }
        self = .microseconds(Int64(value * 1000))
    }

    var inMilliseconds: Double {
        Double(components.seconds) * 1000 + Double(components.attoseconds) / 1e15
    }
}
