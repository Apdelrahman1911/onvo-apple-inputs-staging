/// Runs a `VoiceMachine`: carries out its effects through a `VoiceTransport`, brings the
/// answers back, and keeps what the screen shows about the other seats.
@MainActor
public final class VoiceDriver {
    /// Called after anything readable here may have changed.
    public var onChange: (() -> Void)?
    /// Called twelve times a second while the meter runs. Nothing but `level` changed.
    public var onLevel: ((Double) -> Void)?

    public var link: VoiceMachine.Link { machine.link }
    public var mic: VoiceMachine.Mic { machine.mic }
    public var micIssue: VoiceIssue? { machine.micIssue }
    public var canSpeak: Bool { machine.canSpeak }
    public var isInterrupted: Bool { machine.isInterrupted }
    /// The room has the device's audio, so it can go on in the background.
    public var isActive: Bool { machine.needsAudio }
    public var level: Double { meter.value }
    public private(set) var output: String?
    public private(set) var speaking: Set<String> = []
    public var silenced: Set<String> { mix.silenced }
    /// Seats the player made louder or quieter, for this room.
    public var volumes: [String: Double] { mix.chosen }
    public var isPaused: Bool { mix.isPaused }

    /// Seats in the audio channel, with the own one once it is connected.
    public var listeners: Set<String> {
        guard let selfID, link == .connected else { return [] }
        return others.union([selfID])
    }
    public var openMics: Set<String> {
        guard let selfID, mic == .live else { return otherMics }
        return otherMics.union([selfID])
    }

    /// 1 is how loud the person sends. Twice that is the most a voice takes without distortion.
    public nonisolated static let volumeRange = 0.0...2.0

    private let transport: any VoiceTransport
    private let access: () async throws -> RoomVoiceAccess
    private let wait: @Sendable (Duration) async throws -> Void

    private var machine = VoiceMachine()
    private var mix = VoiceMix()
    private var meter = VoiceLevel()
    private var isMeterWanted = false
    private var isMetering = false
    private var hasAudio = false
    private var room: String?
    private var selfID: String?
    /// Everybody else in the room, with or without a voice connection.
    private var seats: Set<String> = []
    private var others: Set<String> = []
    private var otherMics: Set<String> = []
    private var sentVolumes: [String: Double] = [:]
    /// The connection whose reports are shown.
    private var current: Int?
    /// Publishing and unpublishing on one connection, strictly in the order of the taps.
    private var lanes: [Int: Task<Void, Never>] = [:]

    /// - Parameters:
    ///   - access: asks the room for a media grant. It is valid for 45 seconds and used once.
    ///   - wait: sleeps. Tests bring their own time.
    public init(transport: any VoiceTransport, access: @escaping () async throws -> RoomVoiceAccess,
                wait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.transport = transport
        self.access = access
        self.wait = wait
        transport.onEvent = { [weak self] in self?.receive($0) }
    }

    // MARK: Commands

    public func update(_ snapshot: RoomSnapshot?) {
        if snapshot?.id != room {
            room = snapshot?.id
            mix = VoiceMix()
        }
        selfID = snapshot?.selfID
        seats = Set(snapshot?.members.map(\.id).filter { $0 != snapshot?.selfID } ?? [])
        if mix.range != snapshot?.channels.range { mix.range = snapshot?.channels.range }
        send(.seat(VoiceSeat(snapshot)))
    }

    /// The room goes on with another game. The next `update(_:)` brings it, or ends the call.
    /// - Parameter keepsCall: the service lets this seat talk on until then.
    public func leaveGame(keepsCall: Bool) { send(keepsCall ? .moving : .seat(nil)) }

    public func toggleMic() {
        // Nobody wants to talk to people they do not hear.
        if mic == .off { mix.isPaused = false }
        send(.toggleMic)
    }

    public func retry() {
        mix.isPaused = false
        send(.retry)
    }

    /// Quiet in both directions, for the pause button outside the app. The seat in the
    /// channel stays, and only a tap in the app opens the microphone again.
    public func setPaused(_ paused: Bool) {
        mix.isPaused = paused
        if paused { send(.closeMic) } else { finish() }
    }

    public func setOnline(_ online: Bool) { send(.online(online)) }

    public func toggleSilence(of seat: String) {
        if mix.silenced.remove(seat) == nil { mix.silenced.insert(seat) }
        finish()
    }

    public func setVolume(_ volume: Double, of seat: String) {
        mix.setVolume(volume, of: seat)
        finish()
    }

    public func move(_ positions: [String: [Double]]) {
        guard let selfID, mix.range != nil else { return }
        mix.move(positions, listener: selfID, speakers: others)
        sendVolumes()
    }

    /// The meter runs only while somebody looks at it and the microphone is live.
    public func setMeterVisible(_ visible: Bool) {
        isMeterWanted = visible
        finish()
    }

    // MARK: Events

    private func receive(_ event: VoiceTransportEvent) {
        switch event {
        case .reconnecting(let id): send(.reconnecting(connection: id))
        case .reconnected(let id): send(.connected(connection: id))
        case .disconnected(let id, let channelDeleted):
            if id == current { forgetOthers() }
            send(.disconnected(connection: id, channelDeleted: channelDeleted))
        case .roster(let id, let listeners, let openMics):
            guard id == current else { return }
            others = listeners
            otherMics = openMics
            finish()
        case .speaking(let id, let seats):
            guard id == current, speaking != seats else { return }
            speaking = seats
            finish()
        case .interrupted: send(.interrupted)
        case .resumed(let pause, let asAsked): send(.resumed(after: pause, asAsked: asAsked))
        case .microphoneLost(let issue): send(.microphoneLost(issue))
        case .output(let name):
            output = name
            finish()
        }
    }

    private func send(_ event: VoiceMachine.Event) {
        let effects = machine.handle(event)
        if machine.needsAudio, !hasAudio {
            hasAudio = true
            transport.startAudio()
        }
        effects.forEach(run)
        if !machine.needsAudio, hasAudio {
            hasAudio = false
            transport.stopAudio()
        }
        finish()
    }

    private func finish() {
        sendVolumes()
        syncMeter()
        onChange?()
    }

    // MARK: Effects

    private func run(_ effect: VoiceMachine.Effect) {
        switch effect {
        case .requestAccess(let id): requestAccess(id)
        case .connect(let id, let url, let token): connect(id, url: url, token: token)
        case .disconnect(let id):
            if id == current { current = nil }
            forgetOthers()
            lanes[id] = nil
            transport.disconnect(id)
        case .startRotationTimer(let id): startRotationTimer(id)
        case .startWishTimer(let id): startWishTimer(id)
        case .startMoveTimer(let id): startMoveTimer(id)
        case .openMicrophone(let id): openMicrophone(id)
        case .closeMicrophone(let id): transport.closeMicrophone(id)
        case .publish(let connection, let capture, let bitrate): publish(capture, on: connection, bitrate: bitrate)
        case .unpublish(let connection):
            queue(on: connection) { await $0.transport.unpublish(from: connection) }
        }
    }

    private func requestAccess(_ id: Int) {
        current = id
        Task { [weak self, access] in
            do {
                let grant = try await access()
                self?.send(.granted(connection: id, grant))
            } catch {
                self?.send(.connectFailed(connection: id, .access))
            }
        }
    }

    private func connect(_ id: Int, url: String, token: String) {
        Task { [weak self, transport] in
            // The seat can be gone before this starts. Nobody would close that connection.
            guard self?.current == id else { return }
            do {
                try await transport.connect(id, url: url, token: token)
                self?.send(.connected(connection: id))
            } catch {
                self?.send(.connectFailed(connection: id, error as? VoiceIssue ?? .media))
            }
        }
    }

    private func startRotationTimer(_ id: Int) {
        Task { [weak self, wait] in
            try? await wait(VoiceMachine.rotationPatience)
            self?.send(.rotationExpired(connection: id))
        }
    }

    private func startWishTimer(_ id: Int) {
        Task { [weak self, wait] in
            try? await wait(VoiceMachine.wishPatience)
            self?.send(.wishExpired(wish: id))
        }
    }

    private func startMoveTimer(_ id: Int) {
        Task { [weak self, wait] in
            try? await wait(VoiceMachine.movePatience)
            self?.send(.moveExpired(move: id))
        }
    }

    private func openMicrophone(_ id: Int) {
        Task { [weak self, transport] in
            guard self?.machine.mayOpen(capture: id) == true else { return }
            do {
                try await transport.openMicrophone(id)
                self?.send(.captured(capture: id))
            } catch {
                self?.send(.captureFailed(capture: id, error as? VoiceIssue ?? .microphoneFailed))
            }
        }
    }

    private func publish(_ capture: Int, on connection: Int, bitrate: Int) {
        queue(on: connection) { driver in
            guard driver.machine.mayPublish(connection: connection, capture: capture) else { return }
            do {
                try await driver.transport.publish(capture, on: connection, bitrate: bitrate)
                driver.send(.published(connection: connection, capture: capture))
            } catch {
                driver.send(.publishFailed(connection: connection, capture: capture))
            }
        }
    }

    private func queue(on connection: Int, _ work: @escaping @MainActor (VoiceDriver) async -> Void) {
        let previous = lanes[connection]
        lanes[connection] = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await work(self)
        }
    }

    // MARK: Others

    private func forgetOthers() {
        others = []
        otherMics = []
        speaking = []
        sentVolumes = [:]
    }

    private func sendVolumes() {
        // A voice can sound before the roster names it, after every change of the channel. A
        // silenced or quiet seat must not be loud for that moment, nor anybody during a pause.
        let volumes = mix.volumes(for: others.union(mix.special).union(mix.isPaused ? seats : []))
        guard volumes != sentVolumes else { return }
        sentVolumes = volumes
        transport.setVolumes(volumes)
    }

    private func syncMeter() {
        let isNeeded = isMeterWanted && mic == .live && !isInterrupted
        guard isNeeded != isMetering else { return }
        isMetering = isNeeded
        meter.reset()
        onLevel?(meter.value)
        guard isNeeded else { return transport.setMeter(nil) }
        transport.setMeter { [weak self] energy in
            guard let self, isMetering else { return }
            let before = meter.value
            meter.hear(energy)
            if meter.value != before { onLevel?(meter.value) }
        }
    }
}
