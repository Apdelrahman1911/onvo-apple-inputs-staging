/// How loud every other seat is for this player.
struct VoiceMix: Equatable {
    /// Hearing distance in game units. Without one everybody is equally loud.
    var range: Double? {
        didSet { if range == nil { distance = [:] } }
    }
    var silenced: Set<String> = []
    /// What the player chose for single seats, on top of the distance. Seats at 1 are absent.
    private(set) var chosen: [String: Double] = [:]
    /// The player paused the room on the lock screen.
    var isPaused = false
    private var distance: [String: Double] = [:]

    /// Steps nobody can hear, so that small movements do not reach the audio engine.
    private static let steps = 64.0

    /// Seats that are not simply as loud as they were sent.
    var special: Set<String> { silenced.union(chosen.keys).union(distance.keys) }

    mutating func setVolume(_ volume: Double, of seat: String) {
        let volume = min(max(volume, VoiceDriver.volumeRange.lowerBound), VoiceDriver.volumeRange.upperBound)
        chosen[seat] = volume == 1 ? nil : volume
    }

    mutating func move(_ positions: [String: [Double]], listener: String, speakers: Set<String>) {
        guard let range else { return }
        for seat in speakers {
            guard let volume = SpatialMix.volume(from: positions[listener], to: positions[seat], range: range) else { return }
            distance[seat] = (volume * Self.steps).rounded() / Self.steps
        }
    }

    func volumes(for speakers: Set<String>) -> [String: Double] {
        Dictionary(uniqueKeysWithValues: speakers.map { ($0, volume(of: $0)) })
    }

    private func volume(of seat: String) -> Double {
        isPaused || silenced.contains(seat) ? 0 : (distance[seat] ?? 1) * (chosen[seat] ?? 1)
    }
}
