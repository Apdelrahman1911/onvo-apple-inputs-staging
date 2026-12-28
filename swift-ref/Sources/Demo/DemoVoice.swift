#if DEBUG
import OnvoPlay

/// The voice of a `DemoRoom`: it shows who talks. There is no sound, no microphone and no network.
@MainActor
final class DemoVoice: VoiceTransport {
    var onEvent: ((VoiceTransportEvent) -> Void)?
    private var talk: Task<Void, Never>?
    private var meter: Task<Void, Never>?

    func startAudio() {}
    func stopAudio() {}

    func connect(_ connection: Int, url: String, token: String) async throws {
        talk?.cancel()
        talk = Task { [weak self] in
            let friends = DemoRoom.friends
            // Reports count once the connection does.
            try? await Task.sleep(for: .milliseconds(200))
            var turn = 0
            while !Task.isCancelled {
                self?.onEvent?(.roster(connection: connection, listeners: Set(friends), openMics: Set(friends.prefix(2))))
                // Somebody always talks, so that no picture depends on luck.
                self?.onEvent?(.speaking(connection: connection, seats: [friends[turn % 2]]))
                turn += 1
                try? await Task.sleep(for: .seconds(2.6))
            }
        }
    }

    func disconnect(_ connection: Int) { talk?.cancel() }

    func openMicrophone(_ capture: Int) async throws {}
    func closeMicrophone(_ capture: Int) {}
    func publish(_ capture: Int, on connection: Int, bitrate: Int) async throws {}
    func unpublish(from connection: Int) async {}
    func setVolumes(_ volumes: [String: Double]) {}

    func setMeter(_ report: ((Double) -> Void)?) {
        meter?.cancel()
        guard let report else { return }
        meter = Task {
            while !Task.isCancelled {
                report(.random(in: 0.002...0.05))
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }
}
#endif
