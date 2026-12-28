import Foundation

/// Gets a ticket, waiting in line when the service says so, and takes the seat with it.
struct RoomAdmission: Sendable {
    enum Door: Sendable {
        case create
        case join(String)
        /// Back to a seat this grant already has.
        case resume(String)

        fileprivate var path: String {
            switch self {
            case .create: "rooms"
            case .join(let room): "rooms/" + room + "/join"
            case .resume(let room): "rooms/" + room + "/resume"
            }
        }
    }

    private static let handshakeLimit = Duration.seconds(5)
    private static let upgradeAttempts = 3

    let api: PlayAPI
    let grant: String
    let environment: PlayEnvironment
    let progress: @Sendable (RoomWait) -> Void

    private var time: any PlayTime { environment.time }

    func enter(_ door: Door, options: RawJSON) async throws -> RoomConnection {
        let ticket = try await acquire(door, options: options)
        guard RoomRules.isRoomID(ticket.roomId) else { throw PlayError.serviceUnavailable }
        let url = try PlayEndpoint.socket(ticket.socketUrl, instead: api.endpoint.socket)
        let handshake = SeatHandshake(room: ticket.roomId, shard: ticket.shard, environment: environment) { [progress] in
            progress(.approval(expiresAt: $0))
        }
        let seat = try await connect(handshake, ticket, url)
        let service = SeatService(api: api, grant: grant, room: ticket.roomId)
        return await RoomConnection.open(seat, ticket: ticket, url: url, service: service, environment: environment)
    }

    // MARK: Ticket

    /// Only an explicit answer to wait is ever repeated. After a timeout the outcome is
    /// unknown, and a second request could create a second room.
    private func acquire(_ door: Door, options: RawJSON) async throws -> SeatTicket {
        var isInLine = false
        do {
            while true {
                do {
                    return try await api.play(door.path, body: options, grant: grant).decoded()
                } catch let refusal as PlayError {
                    guard let delay = refusal.retryAfter else { throw refusal }
                    switch (door, refusal.code) {
                    case (.join, "connection_capacity") where refusal.status == 429:
                        progress(.capacity)
                    case (.create, "room_queued"):
                        isInLine = true
                        progress(.queue(position: refusal.queuePosition ?? 0))
                    default:
                        throw refusal
                    }
                    let pause = max(.seconds(1), min(.seconds(15), delay))
                    try await sleep(pause + .milliseconds(Int(time.random() * 250)))
                }
            }
        } catch {
            if isInLine, Task.isCancelled { leaveLine() }
            throw error
        }
    }

    private func leaveLine() {
        Task { [api, grant] in _ = try? await api.play("queue/cancel", body: .object([]), grant: grant) }
    }

    // MARK: Socket

    /// A connection that never opened cannot have carried the one-use ticket, so it may be
    /// tried again within the original five seconds. Later failures never reuse a ticket.
    private func connect(_ handshake: SeatHandshake, _ ticket: SeatTicket, _ url: URL) async throws -> SeatHandshake.Seat {
        let deadline = time.now() + Self.handshakeLimit
        for attempt in 1... {
            do {
                return try await handshake.take(ticket, at: url, within: deadline - time.now())
            } catch is SeatHandshake.NeverOpened {
                guard attempt < Self.upgradeAttempts else { break }
                let delay = Duration.milliseconds(Int(150 * Double(1 << (attempt - 1)) + time.random() * 150))
                guard time.now() + delay < deadline else { throw PlayError.timeout }
                try await sleep(delay)
            }
        }
        throw PlayError.connectionLost
    }

    private func sleep(_ duration: Duration) async throws {
        do {
            try await time.sleep(for: duration)
        } catch {
            throw PlayError.cancelled
        }
    }
}
