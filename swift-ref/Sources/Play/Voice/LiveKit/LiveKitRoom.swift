#if canImport(LiveKit)
import Foundation
import LiveKit
import OnvoPlay
import os

/// One connection to one audio channel. A new channel always gets a new object, so late
/// news from the old one cannot be mistaken for the present.
final class LiveKitRoom: NSObject, Sendable {
    private struct State {
        /// The service accepted the grant. A failure after that is about the audio network.
        var isJoined = false
        var isClosed = false
        var voices: [String: RemoteAudioTrack] = [:]
        var volumes: [String: Double]
        /// The one microphone that may be published here.
        var microphone: LocalAudioTrack?
    }

    private let id: Int
    /// With its module: the app has a `Room` too, and the package has `RoomOptions`.
    private let room: LiveKit.Room
    private let engine: LiveKitEngine
    private let state: OSAllocatedUnfairLock<State>
    private let report: @MainActor @Sendable (VoiceTransportEvent) -> Void

    init(id: Int, volumes: [String: Double], engine: LiveKitEngine,
         report: @escaping @MainActor @Sendable (VoiceTransportEvent) -> Void) {
        self.id = id
        self.engine = engine
        self.report = report
        state = OSAllocatedUnfairLock(initialState: State(volumes: volumes))
        // The capture belongs to the player's tap and not to a channel, so it goes on when
        // the channel is replaced.
        room = LiveKit.Room(roomOptions: LiveKit.RoomOptions(defaultAudioCaptureOptions: LiveKitEngine.capture,
                                                             stopLocalTrackOnUnpublish: false))
        super.init()
        room.add(delegate: self)
    }

    /// An unreachable service gets a second try. Everything later has its own recovery.
    func connect(url: String, token: String) async throws {
        var isRetry = false
        while !isClosed {
            do {
                try await room.connect(url: url, token: token)
                if isClosed { break }
                return sendRoster()
            } catch {
                if isClosed { break }
                if state.withLock({ $0.isJoined }) { throw VoiceIssue.media }
                if isRetry { throw VoiceIssue.signal }
                isRetry = true
            }
        }
        // LiveKit ignores a disconnect that comes before its own first step, and connects.
        await room.disconnect()
        throw CancellationError()
    }

    func disconnect() async {
        state.withLock { $0.isClosed = true }
        await room.disconnect()
    }

    private var isClosed: Bool { state.withLock { $0.isClosed } }

    // MARK: Microphone

    /// Continuous mono Opus with redundancy, like the browser player.
    func publish(_ track: LocalAudioTrack, bitrate: Int) async throws {
        state.withLock { $0.microphone = track }
        let options = AudioPublishOptions(encoding: AudioEncoding(maxBitrate: bitrate), dtx: false, red: true)
        try await room.localParticipant.publish(audioTrack: track, options: options)
    }

    func unpublish() async {
        state.withLock { $0.microphone = nil }
        for case let publication as LocalTrackPublication in room.localParticipant.audioTracks {
            try? await room.localParticipant.unpublish(publication: publication)
        }
    }

    // MARK: Voices

    func setVolumes(_ volumes: [String: Double]) {
        let changed = state.withLock { state in
            let changed = state.voices.filter { state.volumes[$0.key] != volumes[$0.key] }
            state.volumes = volumes
            return changed
        }
        for (seat, voice) in changed { applyVolume(of: seat, to: voice) }
    }

    /// Reads the volume when its turn comes. A new voice and a change of the mix arrive on
    /// different threads, and the older value must not win.
    private func applyVolume(of seat: String, to voice: RemoteAudioTrack) {
        engine.perform { [state] in voice.volume = state.withLock { $0.volumes[seat] ?? 1 } }
    }

    // MARK: Reports

    private func send(_ event: VoiceTransportEvent) {
        // The main queue keeps the order. Separate tasks would not.
        DispatchQueue.main.async { [report] in MainActor.assumeIsolated { report(event) } }
    }

    private func sendRoster() {
        let others = room.remoteParticipants
        let speakers = others.filter { $0.value.isMicrophoneEnabled() }
        send(.roster(connection: id, listeners: Self.seats(others.keys), openMics: Self.seats(speakers.keys)))
    }

    private static func seats(_ identities: some Sequence<Participant.Identity>) -> Set<String> {
        Set(identities.map(\.stringValue))
    }
}

// MARK: - RoomDelegate

extension LiveKitRoom: RoomDelegate {
    func room(_ room: LiveKit.Room, participant: Participant, didUpdateState state: ParticipantState) {
        // The first news about ourselves comes with the answer to the grant.
        if participant is LocalParticipant, state != .unknown { self.state.withLock { $0.isJoined = true } }
    }

    func roomIsReconnecting(_ room: LiveKit.Room) { send(.reconnecting(connection: id)) }

    func roomDidReconnect(_ room: LiveKit.Room) {
        send(.reconnected(connection: id))
        sendRoster()
    }

    func room(_ room: LiveKit.Room, didDisconnectWithError error: LiveKitError?) {
        guard !isClosed else { return }
        send(.disconnected(connection: id, channelDeleted: error?.type == .roomDeleted))
    }

    func room(_ room: LiveKit.Room, participantDidConnect participant: RemoteParticipant) { sendRoster() }
    func room(_ room: LiveKit.Room, participantDidDisconnect participant: RemoteParticipant) { sendRoster() }
    func room(_ room: LiveKit.Room, participant: RemoteParticipant, didPublishTrack publication: RemoteTrackPublication) { sendRoster() }
    func room(_ room: LiveKit.Room, participant: RemoteParticipant, didUnpublishTrack publication: RemoteTrackPublication) { sendRoster() }
    func room(_ room: LiveKit.Room, participant: Participant, trackPublication: TrackPublication, didUpdateIsMuted isMuted: Bool) { sendRoster() }

    func room(_ room: LiveKit.Room, didUpdateSpeakingParticipants participants: [Participant]) {
        send(.speaking(connection: id, seats: Self.seats(participants.compactMap(\.identity))))
    }

    /// A repair publishes the microphone again by itself, and the player may have muted
    /// meanwhile. Nothing would be heard, but everybody would see an open microphone.
    func room(_ room: LiveKit.Room, participant: LocalParticipant, didPublishTrack publication: LocalTrackPublication) {
        guard state.withLock({ $0.microphone !== publication.track }) else { return }
        Task { try? await participant.unpublish(publication: publication) }
    }

    func room(_ room: LiveKit.Room, participant: RemoteParticipant, didSubscribeTrack publication: RemoteTrackPublication) {
        guard let seat = participant.identity?.stringValue, let voice = publication.track as? RemoteAudioTrack else { return }
        // A room carries microphones and nothing else.
        guard publication.source == .microphone else { return engine.perform { voice.volume = 0 } }
        state.withLock { $0.voices[seat] = voice }
        applyVolume(of: seat, to: voice)
        sendRoster()
    }

    func room(_ room: LiveKit.Room, participant: RemoteParticipant, didUnsubscribeTrack publication: RemoteTrackPublication) {
        guard let seat = participant.identity?.stringValue else { return }
        state.withLock { state in
            // The seat may already have a newer track.
            if state.voices[seat] === publication.track { state.voices[seat] = nil }
        }
    }
}
#endif
