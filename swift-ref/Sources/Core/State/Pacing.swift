import Foundation

/// How code waits. Tests replace it to move time by hand.
typealias Sleep = @Sendable (Duration) async throws -> Void

enum Pause {
    static let real: Sleep = { try await Task.sleep(for: $0) }
}

/// Growing pauses between attempts, spread out so that many devices do not return together.
struct Backoff: Sendable {
    var first: Duration = .seconds(2)
    var longest: Duration = .seconds(60)
    private(set) var failures = 0

    /// `atLeast` is what the server asked for with `Retry-After`.
    mutating func next(atLeast floor: Duration? = nil, chance: Double = .random(in: 0...1)) -> Duration {
        let steps = Double(1 << min(failures, 5))
        failures += 1
        let spread = min(first * steps, longest) * (0.7 + 0.6 * chance)
        return max(spread, floor ?? .zero) + .milliseconds(200) * chance
    }

    mutating func reset() { failures = 0 }
}
