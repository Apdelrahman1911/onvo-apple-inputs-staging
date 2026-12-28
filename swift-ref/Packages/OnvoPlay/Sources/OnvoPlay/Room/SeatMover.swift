import Foundation

/// Takes one seat along to the game its room went on with.
///
/// The service holds the seat for less than a minute. The proof of it stays good until a socket
/// has taken the new ticket, so everything here may be tried again until then.
struct SeatMover: Sendable {
    private static let delays: [Double] = [300, 600, 1200, 2000, 3000]
    /// The service keeps the seat for 45 seconds, and for an absent host a little longer.
    private static let window = Duration.seconds(45)

    /// The seat as it was in the game before.
    let service: SeatService
    let environment: PlayEnvironment

    private var time: any PlayTime { environment.time }

    func move() async throws -> RoomMove {
        let deadline = time.now() + Self.window
        for attempt in 0... {
            do {
                return try await take()
            } catch {
                guard !Task.isCancelled, let refusal = error as? PlayError, Self.isWorthAnother(refusal) else { throw error }
                let pause = Self.delays[min(attempt, Self.delays.count - 1)] + time.random() * 200
                guard time.now() + .milliseconds(Int(pause)) < deadline else { throw error }
                do {
                    try await time.sleep(for: .milliseconds(Int(pause)))
                } catch {
                    throw PlayError.cancelled
                }
            }
        }
        throw PlayError.connectionLost
    }

    /// The host may have chosen once more, and then the next answer names that game.
    private static func isWorthAnother(_ error: PlayError) -> Bool {
        error.code == PlayError.gameChanged.code || (error != .cancelled && !RoomConnection.isFinal(error))
    }

    private func take() async throws -> RoomMove {
        let next = try await service.handoff()
        let api = PlayAPI(endpoint: try service.api.endpoint.with(game: next.game), transport: service.api.transport)
        let admission = RoomAdmission(api: api, grant: next.token, environment: environment) { _ in }
        let room = try await admission.enter(.resume(service.room), options: .object([]))
        guard await room.snapshot().generation == next.generation else {
            Task { await room.leave() }
            throw PlayError.gameChanged
        }
        return RoomMove(game: next.game, version: next.version, link: room)
    }
}
