import Foundation
import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import OnvoPlay

/// The local service these tests run against:
/// - `ONVO_PLAY_API`: its base address, ending in `/v3`.
/// - `ONVO_PLAY_MEMBERS`: `name=token` pairs separated by commas. `host`, `friend` and `plus`.
/// - `ONVO_PLAY_PEER`: address of apps/ios/scripts/play-peer.mjs, running with another member's token.
///
/// On Linux, Foundation finds WebSockets only in a libcurl that was built with them.
struct IntegrationStack {
    static let game = "rooftails"

    let api: URL
    let peer: Peer
    private let tokens: [String: String]
    /// The service limits new grants, so a player keeps its grant for the whole run.
    private static let players = Locked<[String: LivePlayer]>([:])

    init() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let api = environment["ONVO_PLAY_API"].flatMap(URL.init(string:)),
              let peer = environment["ONVO_PLAY_PEER"].flatMap(URL.init(string:)), let members = environment["ONVO_PLAY_MEMBERS"]
        else { throw XCTSkip("Set ONVO_PLAY_API, ONVO_PLAY_MEMBERS and ONVO_PLAY_PEER to run against a local service") }
        self.api = api
        self.peer = Peer(address: peer)
        tokens = Dictionary(uniqueKeysWithValues: members.split(separator: ",").map {
            let pair = $0.split(separator: "=", maxSplits: 1).map(String.init)
            return (pair[0], pair[1])
        })
    }

    func player(_ name: String?) throws -> LivePlayer {
        let token = try name.map { try XCTUnwrap(tokens[$0], "No token for \($0)") }
        return try Self.players.withLock { players in
            if let player = players[name ?? "guest"] { return player }
            let player = try LivePlayer(name: name, token: token, api: api)
            players[name ?? "guest"] = player
            return player
        }
    }
}

/// A native player with the real network and clock.
struct LivePlayer {
    let client: PlayClient
    let sockets = LossyDialer()

    init(name: String?, token: String?, api: URL, guestPass: GuestPass = PassBox().pass()) throws {
        var environment = PlayEnvironment.live()
        environment.dialer = sockets
        client = try PlayClient(game: PlayGame(id: IntegrationStack.game, title: "Rooftails", online: true), api: api, sessionID: name,
                                identity: TestIdentity(session: name, token: token, guestPass: guestPass), environment: environment)
    }

    func create(_ options: RoomOptions) async throws -> LiveSeat {
        LiveSeat(try await client.create(options) { _ in })
    }

    func join(_ room: String, _ options: RoomJoinOptions = .init(), progress: @escaping @Sendable (RoomWait) -> Void = { _ in }) async throws -> LiveSeat {
        LiveSeat(try await client.join(room, options, progress: progress))
    }
}

struct LiveSeat {
    let room: any RoomLink
    let log = EventLog()

    init(_ room: any RoomLink) {
        self.room = room
        log.follow(room.events)
    }

    func waitFor(_ event: RoomEvent, file: StaticString = #filePath, line: UInt = #line) async {
        await eventually("\(event) in \(log.events)", file: file, line: line) { log.events.contains(event) }
    }

    func waitFor(_ message: String, file: StaticString = #filePath, line: UInt = #line, _ condition: (RoomSnapshot) -> Bool) async {
        await eventually(message, file: file, line: line) { condition(await room.snapshot()) }
    }
}

/// Real sockets that the test can cut.
final class LossyDialer: PlaySocketDialer {
    private let sockets = Locked<[LossySocket]>([])

    func dial(_ url: URL, subprotocol: String?) -> any PlaySocket {
        let socket = LossySocket(URLSessionDialer().dial(url, subprotocol: subprotocol))
        sockets.withLock { $0.append(socket) }
        return socket
    }

    func cut() { sockets.withLock { $0.last }?.cut() }
}

final class LossySocket: PlaySocket {
    let events: AsyncStream<SocketEvent>
    private let output: AsyncStream<SocketEvent>.Continuation
    private let socket: any PlaySocket

    init(_ socket: any PlaySocket) {
        self.socket = socket
        (events, output) = AsyncStream.makeStream()
        Task { [output] in
            for await event in socket.events { output.yield(Self.withRoomCode(event)) }
            output.finish()
        }
    }

    /// Foundation on Linux has no close codes of its own for applications and reports 1003
    /// for all of them. Apple's keeps the number.
    private static func withRoomCode(_ event: SocketEvent) -> SocketEvent {
        #if canImport(FoundationNetworking)
        if case .closed(1003, let reason) = event, !reason.isEmpty { return .closed(code: 4000, reason: reason) }
        #endif
        return event
    }

    var bufferedBytes: Int { socket.bufferedBytes }
    func send(_ text: String) { socket.send(text) }
    func send(_ bytes: [UInt8]) { socket.send(bytes) }
    func ping(_ answer: @escaping @Sendable (Bool) -> Void) { socket.ping(answer) }
    func close(code: Int, reason: String) {
        output.finish()
        socket.close(code: code, reason: reason)
    }

    func cut() {
        output.yield(.closed(code: 1006, reason: ""))
        socket.close(code: 1001, reason: "")
    }
}

/// The player on the JavaScript SDK.
struct Peer: Sendable {
    let address: URL

    @discardableResult
    func join(_ room: String, options: String = "{}") async throws -> JSONValue {
        try await post("join", #"{"game":"\#(IntegrationStack.game)","room":"\#(room)","options":\#(options)}"#)
    }

    @discardableResult
    func call(_ method: String, _ args: String = "[]") async throws -> JSONValue {
        try await post("call", #"{"method":"\#(method)","args":\#(args)}"#)
    }

    func state() async throws -> JSONValue { try await post("log", "") }

    /// Waits until the player has seen an entry with these members.
    func waitFor(_ expected: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        let expected = try JSONSlices(expected)
        let names = ["type", "from", "name", "data", "private", "text", "channel", "to", "collection", "key"]
        await eventually("the JavaScript player to see \(expected)", file: file, line: line) {
            guard let log = try? await state()["log"]?.array else { return false }
            return log.contains { entry in names.allSatisfy { expected[$0] == nil || expected.value($0) == entry[$0] } }
        }
    }

    private func post(_ action: String, _ body: String) async throws -> JSONValue {
        var request = URLRequest(url: address.appendingPathComponent(action))
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        let answer = try JSONValue(parsing: String(decoding: data, as: UTF8.self))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw PlayError(answer["error"]?.string ?? "peer_failed") }
        return answer
    }
}
