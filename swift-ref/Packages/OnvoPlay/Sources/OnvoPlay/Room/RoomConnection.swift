import Foundation

/// One seat in a room over one socket at a time. Mirrors `openRoom` in packages/onvo/src/index.ts.
///
/// Commands wait for the answer of the room. Signals do not and may be lost. When the
/// connection is lost the seat is resumed; only a refusal by the service ends it.
actor RoomConnection: RoomLink {
    static let maxPending = 64
    static let maxCommandBacklog = 128 * 1024
    static let maxSignalBacklog = 32 * 1024

    nonisolated let id: String
    nonisolated let events: AsyncStream<RoomEvent>
    private let feed = RoomFeed()

    let service: SeatService
    let environment: PlayEnvironment
    let handshake: SeatHandshake
    let recoveryWindow: Duration
    var time: any PlayTime { environment.time }

    var room: RoomSnapshot
    var isStopped = false
    var url: URL
    /// The live socket. Nil while the seat is being resumed and after the end.
    var socket: (any PlaySocket)?

    private var sequence = 0
    private var pending: [String: PendingCommand] = [:]

    private var reader: MotionReader?
    private var writer: MotionWriter?
    private var pacer = SignalPacer()
    private var pacing: Task<Void, Never>?

    var renewal: Task<Void, Never>?
    var recovery = Recovery()

    private struct PendingCommand {
        let type: String
        let answer: CheckedContinuation<RawJSON?, any Error>
        let deadline: Task<Void, Never>
    }

    static func open(_ seat: SeatHandshake.Seat, ticket: SeatTicket, url: URL, service: SeatService,
                     environment: PlayEnvironment) async -> RoomConnection {
        let connection = RoomConnection(seat, ticket: ticket, url: url, service: service, environment: environment)
        await connection.adopt(seat, renewAfter: ticket.renewAfterMs)
        return connection
    }

    private init(_ seat: SeatHandshake.Seat, ticket: SeatTicket, url: URL, service: SeatService, environment: PlayEnvironment) {
        id = ticket.roomId
        events = feed.stream()
        self.service = service
        self.environment = environment
        self.url = url
        handshake = SeatHandshake(room: ticket.roomId, shard: ticket.shard, environment: environment)
        recoveryWindow = min(.seconds(90), max(.zero, Duration(milliseconds: ticket.recoveryMs) ?? .zero))
        room = seat.snapshot
    }

    deinit {
        renewal?.cancel()
        socket?.close(code: 1000, reason: "")
        feed.finish()
    }

    // MARK: Connection

    /// Starts using a socket whose handshake is done.
    func adopt(_ seat: SeatHandshake.Seat, renewAfter: Double?) {
        socket = seat.socket
        reader = seat.usesMotion ? MotionReader() : nil
        writer = seat.usesMotion ? MotionWriter() : nil
        room = seat.snapshot
        // The stream keeps everything that arrived since the welcome.
        Task(priority: .userInitiated) { [weak self, socket = seat.socket] in
            for await event in socket.events { await self?.receive(event, from: socket) }
        }
        scheduleRenewal(after: renewAfter)
    }

    private func receive(_ event: SocketEvent, from source: any PlaySocket) {
        guard source === socket, !isStopped else { return }
        switch event {
        case .opened: break
        case .text(let text): receive(text)
        case .binary(let bytes): receive(bytes)
        case .closed(let code, let reason):
            let isFinal = code >= 4000 || code == 1000
            if isFinal { finish(Self.reason(code: code, reason)) } else { connectionLost() }
        }
    }

    /// The room closes with a code of its own and a reason. Everything else is a lost connection.
    static func reason(code: Int, _ reason: String) -> String {
        guard code >= 4000 else { return "connection_lost" }
        if code == 4012 { return PlayError.gameChanged.code }
        return reason.isEmpty ? "denied" : reason
    }

    private func receive(_ text: String) {
        guard let frame = try? RoomFrame(text) else { return refuse("bad_frame") }
        switch frame {
        case .room(let wire):
            guard let next = RoomSnapshot(wire: wire, selfID: room.selfID) else { return refuse("bad_frame") }
            change { $0 = next }
        case .requests(let requests): change { $0.requests = requests }
        case .ack(let id, let error, let access): settle(id, error.map { .failure(PlayError($0)) } ?? .success(access))
        case .events(let events): for event in events { feed.send(event) }
        case .gameChanged(let generation, let keepsVoice):
            finish(PlayError.gameChanged.code, keepsVoice: keepsVoice && generation == room.generation + 1)
        case .waiting, .welcome, .unknown: break
        }
    }

    private func receive(_ bytes: [UInt8]) {
        guard reader != nil else { return refuse("bad_frame") }
        do {
            try reader?.read(bytes) { feed.send(.signal(from: $0.from, name: $0.name, data: $0.data)) }
        } catch {
            refuse("bad_motion")
        }
    }

    /// Both sides no longer agree on the protocol. Resuming would run into the same thing again.
    private func refuse(_ reason: String) {
        socket?.close(code: 4000, reason: reason)
        finish(reason)
    }

    func connectionLost(resumeNow: Bool = false) {
        detach("connection_lost")
        renewal?.cancel()
        change { $0.status = .reconnecting }
        startRecovery(immediately: resumeNow)
    }

    /// Ends the seat for good. The closed snapshot is the last event.
    /// - Parameter keepsVoice: the service lets this seat talk on while it moves to the next game.
    func finish(_ reason: String, keepsVoice: Bool = false) {
        guard !isStopped else { return }
        isStopped = true
        renewal?.cancel()
        recovery.cancel()
        detach(reason)
        change {
            $0.status = .closed
            $0.reason = reason
            $0.keepsVoice = keepsVoice
        }
        feed.finish()
    }

    private func detach(_ reason: String) {
        socket?.close(code: 1000, reason: "")
        socket = nil
        pacing?.cancel()
        pacing = nil
        pacer = SignalPacer()
        writer = nil
        reader = nil
        for (id, command) in pending {
            // The room that closes as it was asked to has answered, with or without the acknowledgement.
            let isDone = (command.type, reason) == ("end", "ended") || (command.type, reason) == ("leave", "left")
            settle(id, isDone ? .success(nil) : .failure(PlayError(reason)))
        }
    }

    func change(_ body: (inout RoomSnapshot) -> Void) {
        body(&room)
        feed.send(.snapshot(room))
    }

    /// A timer on this actor. A cancelled one never runs, even when its time was already up.
    func after(_ delay: Duration, _ action: @escaping @Sendable (isolated RoomConnection) async -> Void) -> Task<Void, Never> {
        Task { [weak self, time] in
            guard (try? await time.sleep(for: delay)) != nil else { return }
            await self?.run(action)
        }
    }

    private func run(_ action: @Sendable (isolated RoomConnection) async -> Void) async {
        guard !Task.isCancelled else { return }
        await action(self)
    }

    // MARK: Commands

    func snapshot() -> RoomSnapshot { room }

    /// Sends a command and waits for its acknowledgement.
    @discardableResult
    func command(_ type: String, _ fields: [(String, RawJSON?)] = []) async throws -> RawJSON? {
        guard !isStopped, room.status == .connected, let socket else { throw PlayError.offline }
        guard pending.count < Self.maxPending, socket.bufferedBytes <= Self.maxCommandBacklog else { throw PlayError("backpressure") }
        sequence += 1
        let id = String(sequence)
        let message = RawJSON.object([("v", RawJSON(1)), ("id", RawJSON(id)), ("type", RawJSON(type))] + fields)
        guard message.byteCount <= RoomRules.maxCommandBytes else { throw PlayError("too_large") }
        return try await withCheckedThrowingContinuation { answer in
            let deadline = after(.seconds(5)) { room in
                room.settle(id, .failure(PlayError("ack_timeout")))
                // A path can die without a notice, and then the system takes minutes to report it.
                await room.reconnectNow()
            }
            pending[id] = PendingCommand(type: type, answer: answer, deadline: deadline)
            socket.send(message.text)
        }
    }

    private func settle(_ id: String, _ result: Result<RawJSON?, any Error>) {
        guard let command = pending.removeValue(forKey: id) else { return }
        command.deadline.cancel()
        command.answer.resume(with: result)
    }

    func leave() async {
        guard !isStopped else { return }
        // Without an answer the seat stays reserved for a while, but this player is gone.
        if room.status == .connected { _ = try? await command("leave") }
        finish("left")
    }

    // MARK: Signals

    func signal(_ name: String, _ data: RawJSON, toGroup: Bool) throws -> Bool {
        try move(name, data, toGroup: toGroup, isCompact: false)
    }

    func sync(_ name: String, _ data: RawJSON, toGroup: Bool) throws -> Bool {
        try move(name, data, toGroup: toGroup, isCompact: true)
    }

    private func move(_ name: String, _ data: RawJSON, toGroup: Bool, isCompact: Bool) throws -> Bool {
        guard RoomRules.isEventName(name) else { throw PlayError("invalid_event") }
        let scope = toGroup ? room.audience.scope : nil
        guard !toGroup || scope != nil, canSignal(scope) else { return false }
        let item = SignalPacer.Item(name: name, data: data, scope: scope, isCompact: isCompact)
        switch pacer.offer(item, now: time.now(), rate: room.signalRate) {
        case .send(let item): return try transmit(item)
        case .dropped: return false
        case .queued:
            schedulePacing()
            return true
        }
    }

    private func canSignal(_ scope: String?) -> Bool {
        guard let socket, room.status == .connected, socket.bufferedBytes <= Self.maxSignalBacklog else { return false }
        return !room.audience.rulesOnly && (scope == nil || scope == room.audience.scope) && room.me?.spectator != true
    }

    private func schedulePacing() {
        guard pacing == nil, let wait = pacer.wait else { return }
        pacing = after(wait) { room in
            room.pacing = nil
            // Nobody waits for the result, and the player may have changed groups meanwhile.
            if let item = room.pacer.next(now: room.time.now(), rate: room.room.signalRate), room.canSignal(item.scope) {
                _ = try? room.transmit(item)
            }
            room.schedulePacing()
        }
    }

    private func transmit(_ item: SignalPacer.Item) throws -> Bool {
        if writer != nil, let value = try? JSONValue(item.data),
           let packet = writer?.encode(name: item.name, data: value, scope: item.scope, compact: item.isCompact) {
            socket?.send(packet)
            return true
        }
        let frame = RawJSON.object([("v", RawJSON(1)), ("type", RawJSON("signal")), ("name", RawJSON(item.name)),
                                    ("data", item.data), ("scope", item.scope.map { RawJSON($0) })])
        guard frame.byteCount <= RoomRules.maxSignalBytes else { throw PlayError("too_large") }
        socket?.send(frame.text)
        return true
    }
}
