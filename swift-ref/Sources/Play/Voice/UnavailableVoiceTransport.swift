#if !canImport(LiveKit)
import OnvoPlay

/// Stands in when the app is built without LiveKit: rooms work, and voice says that its
/// service cannot be reached.
@MainActor
final class UnavailableVoiceTransport: VoiceTransport {
    var onEvent: ((VoiceTransportEvent) -> Void)?

    func startAudio() {}
    func stopAudio() {}
    func connect(_ connection: Int, url: String, token: String) async throws { throw VoiceIssue.signal }
    func disconnect(_ connection: Int) {}
    func openMicrophone(_ capture: Int) async throws { throw VoiceIssue.microphoneFailed }
    func closeMicrophone(_ capture: Int) {}
    func publish(_ capture: Int, on connection: Int, bitrate: Int) async throws { throw VoiceIssue.microphoneFailed }
    func unpublish(from connection: Int) async {}
    func setVolumes(_ volumes: [String: Double]) {}
    func setMeter(_ report: ((Double) -> Void)?) {}
}
#endif
