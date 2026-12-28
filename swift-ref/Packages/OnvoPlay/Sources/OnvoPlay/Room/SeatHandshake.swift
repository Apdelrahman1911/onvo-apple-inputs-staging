import Foundation

/// Turns a ticket into a seat: connects, sends the ticket as the first frame and waits
/// for the welcome, or for the host's decision before that.
struct SeatHandshake: Sendable {
    /// The connection never opened, so the ticket was not sent and is still good.
    struct NeverOpened: Error {}

    struct Seat: Sendable {
        let socket: any PlaySocket
        let snapshot: RoomSnapshot
        /// Both sides agreed on the binary movement form.
        let usesMotion: Bool
    }

    let room: String
    let shard: String?
    let environment: PlayEnvironment
    var onApproval: (@Sendable (Date) -> Void)?

    func take(_ ticket: SeatTicket, at url: URL, within limit: Duration) async throws -> Seat {
        guard !Task.isCancelled else { throw PlayError.cancelled }
        guard limit > .zero else { throw PlayError.timeout }
        let socket = environment.dialer.dial(url, subprotocol: shard.map { "onvo.v1." + $0 })
        let deadline = Deadline(socket: socket, time: environment.time)
        return try await withTaskCancellationHandler {
            deadline.set(limit, code: "timeout")
            defer { deadline.clear() }
            let snapshot = try await welcome(on: socket, ticket: ticket, deadline: deadline)
            try deadline.meet()
            return Seat(socket: socket, snapshot: snapshot, usesMotion: ticket.motion == 1)
        } onCancel: {
            deadline.expire("cancelled")
        }
    }

    private func welcome(on socket: any PlaySocket, ticket: SeatTicket, deadline: Deadline) async throws -> RoomSnapshot {
        var isOpen = false
        var isWaiting = false
        for await event in socket.events where deadline.expired == nil {
            switch event {
            case .opened:
                isOpen = true
                // What the ticket offers and this player can do as well.
                let motion = ticket.motion == 1 ? RawJSON(1) : nil
                let handoff = ticket.handoff == 1 ? RawJSON(1) : nil
                socket.send(RawJSON.object([("v", RawJSON(1)), ("type", RawJSON("auth")), ("ticket", RawJSON(ticket.ticket)),
                                            ("motion", motion), ("handoff", handoff)]).text)
            case .closed(let code, let reason):
                if !isOpen, code == 1006 { throw NeverOpened() }
                throw PlayError(RoomConnection.reason(code: code, reason))
            case .binary:
                throw refuse(socket, "bad_frame")
            case .text(let text):
                guard let frame = try? RoomFrame(text) else { throw refuse(socket, "bad_frame") }
                switch frame {
                case .waiting(room, let expiresAt, let waitMs) where !isWaiting:
                    isWaiting = true
                    // Older servers had a fixed window of one minute.
                    let window = waitMs.map { max(0, min(86_400_000, $0)) } ?? 60_000
                    deadline.set(.milliseconds(window + 5000), code: "request_expired")
                    onApproval?(Date(timeIntervalSince1970: expiresAt / 1000))
                case .welcome(let wire, let selfID):
                    guard let snapshot = RoomSnapshot(wire: wire, selfID: selfID), snapshot.id == room
                    else { throw refuse(socket, "unexpected_welcome") }
                    return snapshot
                default:
                    throw refuse(socket, "unexpected_welcome")
                }
            }
        }
        // A cancelled task ends the stream itself, maybe before the deadline hears of it.
        throw PlayError(deadline.expired ?? (Task.isCancelled ? "cancelled" : "connection_lost"))
    }

    private func refuse(_ socket: any PlaySocket, _ reason: String) -> PlayError {
        socket.close(code: 4000, reason: reason)
        return PlayError(reason)
    }
}

/// Closes the socket when time is up or the wait is cancelled, and remembers why.
private final class Deadline: Sendable {
    private struct State {
        var timer: Task<Void, Never>?
        var expired: String?
        var isMet = false
    }

    private let socket: any PlaySocket
    private let time: any PlayTime
    private let state = Locked(State())

    init(socket: any PlaySocket, time: any PlayTime) {
        self.socket = socket
        self.time = time
    }

    var expired: String? { state.withLock { $0.expired } }

    func set(_ limit: Duration, code: String) {
        let timer = Task { [weak self, time] in
            guard (try? await time.sleep(for: limit)) != nil, !Task.isCancelled else { return }
            self?.expire(code)
        }
        state.withLock { state in
            state.timer?.cancel()
            state.timer = timer
        }
    }

    func clear() {
        state.withLock { $0.timer?.cancel() }
    }

    /// From here on nothing closes the socket any more. Throws when that already happened.
    func meet() throws {
        try state.withLock { state in
            if let code = state.expired { throw PlayError(code) }
            state.isMet = true
        }
    }

    func expire(_ code: String) {
        let isDecisive = state.withLock { state in
            guard !state.isMet, state.expired == nil else { return false }
            state.expired = code
            return true
        }
        if isDecisive { socket.close(code: 1000, reason: "") }
    }
}
