import XCTest
@testable import OnvoPlay

/// A room that is joined and in the hands of the test.
struct Seat {
    let play: Harness
    let room: RoomConnection
    let log = EventLog()

    var socket: ScriptedSocket { play.dialer.sockets.last! }
    var time: ManualTime { play.time }

    init(ticket: String = Sample.ticket(), room welcome: String = Sample.room()) async throws {
        play = try Harness()
        play.transport.on("join", .data(ticket))
        play.dialer.on(ScriptedDialer.welcome(welcome))
        room = try await play.join()
        log.follow(room.events)
    }

    /// Runs a command and lets the room answer it.
    func answered<Value: Sendable>(error: String? = nil, _ operation: @escaping @Sendable (RoomConnection) async throws -> Value) async throws -> (JSONValue, Value) {
        let before = socket.commands.count
        let running = Task { [room] in try await operation(room) }
        await eventually("a command") { socket.commands.count > before }
        let command = socket.commands[before]
        socket.acknowledge(command, error: error)
        return (command, try await running.value)
    }

    func status() async -> RoomSnapshot.Status { await room.snapshot().status }
}

final class EventLog: Sendable {
    private let state = Locked<(events: [RoomEvent], ended: Bool)>(([], false))

    var events: [RoomEvent] { state.withLock { $0.events } }
    var ended: Bool { state.withLock { $0.ended } }
    var statuses: [RoomSnapshot.Status] { snapshots.map(\.status) }
    var snapshots: [RoomSnapshot] { events.compactMap { if case .snapshot(let room) = $0 { room } else { nil } } }

    func follow(_ stream: AsyncStream<RoomEvent>) {
        Task {
            for await event in stream { state.withLock { $0.events.append(event) } }
            state.withLock { $0.ended = true }
        }
    }
}
