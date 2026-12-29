import Foundation
@testable import OnvoPlay

/// The other end of a socket, in the hands of the test.
final class ScriptedSocket: PlaySocket {
    enum Sent: Equatable {
        case text(String)
        case binary([UInt8])
    }

    private struct State {
        var sent: [Sent] = []
        var buffered = 0
        var closed: (code: Int, reason: String)?
        var pings: [@Sendable (Bool) -> Void] = []
    }

    let url: URL
    let subprotocol: String?
    let events: AsyncStream<SocketEvent>
    private let output: AsyncStream<SocketEvent>.Continuation
    private let state = Locked(State())

    init(url: URL, subprotocol: String?) {
        self.url = url
        self.subprotocol = subprotocol
        (events, output) = AsyncStream.makeStream()
    }

    var bufferedBytes: Int {
        get { state.withLock { $0.buffered } }
        set { state.withLock { $0.buffered = newValue } }
    }

    var sent: [Sent] { state.withLock { $0.sent } }
    /// Every text frame after the authentication.
    var commands: [JSONValue] {
        sent.compactMap { if case .text(let text) = $0 { try? JSONValue(parsing: text) } else { nil } }.filter { $0["type"]?.string != "auth" }
    }
    var closed: (code: Int, reason: String)? { state.withLock { $0.closed } }
    var pings: Int { state.withLock { $0.pings.count } }

    func send(_ text: String) { state.withLock { $0.sent.append(.text(text)) } }
    func send(_ bytes: [UInt8]) { state.withLock { $0.sent.append(.binary(bytes)) } }
    func ping(_ answer: @escaping @Sendable (Bool) -> Void) { state.withLock { $0.pings.append(answer) } }

    func close(code: Int, reason: String) {
        state.withLock { $0.closed = $0.closed ?? (code, reason) }
        output.finish()
    }

    // MARK: The server's side

    func open() { output.yield(.opened) }
    func receive(_ text: String) { output.yield(.text(text)) }
    func receive(_ bytes: [UInt8]) { output.yield(.binary(bytes)) }
    func drop(code: Int = 1006, reason: String = "") {
        output.yield(.closed(code: code, reason: reason))
        output.finish()
    }
    func pong(_ isAlive: Bool = true) { state.withLock { $0.pings }.forEach { $0(isAlive) } }

    func acknowledge(_ command: JSONValue, error: String? = nil) {
        receive(RawJSON.object([("type", RawJSON("ack")), ("id", command["id"]!.raw), ("error", error.map { RawJSON($0) })]).text)
    }
}

final class ScriptedDialer: PlaySocketDialer {
    /// What the server does with a new connection.
    typealias Behavior = @Sendable (ScriptedSocket) -> Void

    private let state = Locked((sockets: [ScriptedSocket](), behaviors: [Behavior]()))

    /// The last behavior repeats.
    func on(_ behaviors: Behavior...) { state.withLock { $0.behaviors = behaviors } }
    var sockets: [ScriptedSocket] { state.withLock { $0.sockets } }

    func dial(_ url: URL, subprotocol: String?) -> any PlaySocket {
        let socket = ScriptedSocket(url: url, subprotocol: subprotocol)
        let behavior = state.withLock { state -> Behavior? in
            state.sockets.append(socket)
            return state.behaviors.count > 1 ? state.behaviors.removeFirst() : state.behaviors.first
        }
        behavior?(socket)
        return socket
    }

    /// Opens and welcomes at once.
    static func welcome(_ room: String = Sample.room()) -> Behavior {
        { socket in
            socket.open()
            socket.receive(Sample.welcome(room))
        }
    }
    static let refuseUpgrade: Behavior = { $0.drop() }
}
