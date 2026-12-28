#if canImport(LiveKit)
import AVFAudio
import Foundation
import LiveKit
import OnvoPlay

/// Room voice through LiveKit. It owns one microphone, the media rooms and the order in
/// which they and the device's audio come and go.
@MainActor
final class LiveKitTransport: VoiceTransport {
    var onEvent: ((VoiceTransportEvent) -> Void)?

    private struct Microphone {
        let capture: Int
        var track: LocalAudioTrack?
    }

    private let session: AudioSessionController
    private let engine: LiveKitEngine
    /// The connection that is wanted now, also while its room does not exist yet.
    private var current: Int?
    private var rooms: [Int: LiveKitRoom] = [:]
    private var microphone: Microphone?
    private var meter: MicrophoneMeter?
    private var volumes: [String: Double] = [:]
    private var isActive = false
    private var isInterrupted = false
    /// The last room that is closing. The audio can only be released after it.
    private var closing: Task<Void, Never>?

    init() {
        let relay = SessionRelay()
        session = AudioSessionController { event in
            DispatchQueue.main.async { MainActor.assumeIsolated { relay.transport?.receive(event) } }
        }
        engine = LiveKitEngine(session: session)
        relay.transport = self
    }

    /// Voice is normally stopped before this. If it was not, nothing may go on without an owner.
    deinit {
        if microphone != nil { engine.closeInput() }
        for room in rooms.values { Task { await room.disconnect() } }
        if isActive { session.stop() }
    }

    // MARK: Audio

    func startAudio() {
        isActive = true
        isInterrupted = false
        engine.begin()
        session.start()
    }

    func stopAudio() {
        isActive = false
        Task { [closing] in
            await closing?.value
            if !isActive { session.stop() }
        }
    }

    private func receive(_ event: AudioSessionController.Event) {
        guard isActive else { return }
        switch event {
        case .interrupted:
            isInterrupted = true
            engine.suspend()
            onEvent?(.interrupted)
        case .resumed(let pause, let asAsked):
            isInterrupted = false
            // First the decision about the microphone, then the sound: after a long call it
            // must not open even for a moment.
            onEvent?(.resumed(after: pause, asAsked: asAsked))
            engine.resume { [weak self] in
                DispatchQueue.main.async { [weak self] in self?.onEvent?(.microphoneLost(.microphoneBusy)) }
            }
        case .reset:
            // Reopening a microphone behind the player's back is worse than asking for a tap.
            onEvent?(.microphoneLost(.microphoneInterrupted))
            engine.rebuild()
        case .inputLost: onEvent?(.microphoneLost(.microphoneMissing))
        case .output(let name): onEvent?(.output(name))
        }
    }

    // MARK: Rooms

    func connect(_ connection: Int, url: String, token: String) async throws {
        current = connection
        await engine.prepare()
        // Another tap or a new channel may have come first.
        guard current == connection else { throw CancellationError() }
        let room = LiveKitRoom(id: connection, volumes: volumes, engine: engine) { [weak self] event in
            if let self, current == connection { onEvent?(event) }
        }
        rooms[connection] = room
        try await room.connect(url: url, token: token)
    }

    func disconnect(_ connection: Int) {
        if current == connection { current = nil }
        guard let room = rooms.removeValue(forKey: connection) else { return }
        volumes = [:]
        closing = Task { [closing] in
            await room.disconnect()
            await closing?.value
        }
    }

    func setVolumes(_ volumes: [String: Double]) {
        self.volumes = volumes
        rooms.values.forEach { $0.setVolumes(volumes) }
    }

    // MARK: Microphone

    func openMicrophone(_ capture: Int) async throws {
        microphone = Microphone(capture: capture)
        do {
            try await open(capture)
        } catch {
            closeMicrophone(capture)
            throw LiveKitEngine.issue(for: error)
        }
    }

    private func open(_ capture: Int) async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw VoiceIssue.microphoneDenied }
        try checkOwner(capture)
        if isInterrupted {
            // iOS does not always announce the end. If this was it, the next tap works.
            session.reclaim()
            throw VoiceIssue.microphoneBusy
        }
        guard AVAudioSession.sharedInstance().isInputAvailable else { throw VoiceIssue.microphoneMissing }
        let track = await LocalAudioTrack.createTrack(options: LiveKitEngine.capture)
        try checkOwner(capture)
        microphone?.track = track
        engine.openInput()
        // Recording that starts before the input is there would report success too early.
        await engine.settle()
        try checkOwner(capture)
        try await track.start()
        try checkOwner(capture)
    }

    /// There is one microphone. A capture that was closed while it opened must not touch
    /// the next one.
    private func checkOwner(_ capture: Int) throws {
        if microphone?.capture != capture { throw CancellationError() }
    }

    func closeMicrophone(_ capture: Int) {
        guard let old = microphone, old.capture == capture else { return }
        microphone = nil
        engine.closeInput()
        // Also ends a publication that still waits for the first sound.
        if let track = old.track { Task { try? await track.stop() } }
    }

    func publish(_ capture: Int, on connection: Int, bitrate: Int) async throws {
        guard let room = rooms[connection], let microphone, microphone.capture == capture, let track = microphone.track else {
            throw CancellationError()
        }
        try await room.publish(track, bitrate: bitrate)
    }

    func unpublish(from connection: Int) async {
        await rooms[connection]?.unpublish()
    }

    func setMeter(_ report: ((Double) -> Void)?) {
        if let meter { engine.perform { AudioManager.shared.remove(localAudioRenderer: meter) } }
        meter = report.map { report in MicrophoneMeter { energy in report(energy) } }
        // LiveKit holds it weakly, so it lives as long as it is kept here.
        if let meter { engine.perform { AudioManager.shared.add(localAudioRenderer: meter) } }
    }
}

/// The session controller is made before the transport it reports to.
@MainActor
private final class SessionRelay {
    weak var transport: LiveKitTransport?
}
#endif
