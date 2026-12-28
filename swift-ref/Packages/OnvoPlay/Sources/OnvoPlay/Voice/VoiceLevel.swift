import Foundation

/// Turns the energy of the microphone into a calm movement for the eye: up at once, down
/// slowly, and still in a quiet room.
struct VoiceLevel: Equatable {
    private(set) var value = 0.0

    /// The same floor and ceiling as the steps of the browser player.
    private static let floor = 0.009, ceiling = 0.14
    /// From full to nothing in four reports, about a third of a second.
    private static let release = 0.25

    /// - Parameter energy: root mean square of the samples, 0 to 1.
    mutating func hear(_ energy: Double) {
        value = max(Self.loudness(energy), value - Self.release, 0)
    }

    mutating func reset() { value = 0 }

    private static func loudness(_ energy: Double) -> Double {
        guard energy > floor else { return 0 }
        return min(1, log(energy / floor) / log(ceiling / floor))
    }
}
