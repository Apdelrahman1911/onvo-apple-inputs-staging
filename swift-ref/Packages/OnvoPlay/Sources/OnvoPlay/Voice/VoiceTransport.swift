/// The part of voice that makes sound: the media service, the microphone and the device's
/// audio. Everything that touches an SDK or the system is behind it.
///
/// `connect` and `openMicrophone` may be overtaken by `disconnect` and `closeMicrophone`
/// with the same number. They end soon after that, with any result.
@MainActor
public protocol VoiceTransport: AnyObject {
    var onEvent: ((VoiceTransportEvent) -> Void)? { get set }

    /// Takes the device's audio for a room, before the first connection.
    func startAudio()
    /// Gives it back once the last connection is closed.
    func stopAudio()

    /// - Throws: a `VoiceIssue`, `signal` or `media`.
    func connect(_ connection: Int, url: String, token: String) async throws
    func disconnect(_ connection: Int)

    /// Asks for permission when needed.
    /// - Throws: a `VoiceIssue` about the microphone.
    func openMicrophone(_ capture: Int) async throws
    /// The microphone is off when this returns or a moment later, whatever the network does.
    func closeMicrophone(_ capture: Int)
    func publish(_ capture: Int, on connection: Int, bitrate: Int) async throws
    func unpublish(from connection: Int) async

    /// Loudness by seat, 0 to 1. A seat that is not listed plays as it was sent.
    func setVolumes(_ volumes: [String: Double])
    /// Reports the energy of the own microphone every 80 ms while it is open. Nil stops it.
    func setMeter(_ report: ((Double) -> Void)?)
}

public enum VoiceTransportEvent: Sendable, Equatable {
    /// The media connection broke and is being repaired.
    case reconnecting(connection: Int)
    case reconnected(connection: Int)
    case disconnected(connection: Int, channelDeleted: Bool)
    /// Other seats in the channel, and those with an open microphone.
    case roster(connection: Int, listeners: Set<String>, openMics: Set<String>)
    case speaking(connection: Int, seats: Set<String>)

    /// A call, Siri or an alarm has the audio. Nothing is captured before `resumed`, and
    /// then only if the microphone was not closed in answer to it.
    case interrupted
    /// - Parameter asAsked: the system suggests to go on.
    case resumed(after: Duration, asAsked: Bool)
    case microphoneLost(VoiceIssue)
    /// Name of the current output, such as "AirPods".
    case output(String?)
}
