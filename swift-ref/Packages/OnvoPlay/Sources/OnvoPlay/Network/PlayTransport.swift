import Foundation

struct HTTPRequest: Sendable, Equatable {
    var url: URL
    var method: String
    var headers: [String: String] = [:]
    var body: String?
}

struct HTTPResponse: Sendable {
    var status: Int
    var body: String
    var setCookie: String?
}

/// Requests to the play service. An answer of any status is a response. A `PlayError` such
/// as `offline` or `timeout` means that nothing is known about the outcome.
protocol PlayTransport: Sendable {
    func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

enum SocketEvent: Sendable, Equatable {
    case opened
    case text(String)
    case binary([UInt8])
    /// The connection ended from the other side. 1006 stands for a loss without a close frame.
    case closed(code: Int, reason: String)
}

/// One WebSocket. It starts connecting when it is created and is never used twice.
protocol PlaySocket: AnyObject, Sendable {
    /// In the order they happened. Ends after `closed`, and at once after a local `close`.
    var events: AsyncStream<SocketEvent> { get }
    /// Bytes accepted by `send` that the system has not written yet.
    var bufferedBytes: Int { get }
    /// Keeps the order of the calls. A failure shows up as `closed`.
    func send(_ text: String)
    func send(_ bytes: [UInt8])
    /// Answers with false when the socket failed. A dead path may never answer.
    func ping(_ answer: @escaping @Sendable (Bool) -> Void)
    func close(code: Int, reason: String)
}

protocol PlaySocketDialer: Sendable {
    func dial(_ url: URL, subprotocol: String?) -> any PlaySocket
}

/// What the play service client needs from the outside world.
struct PlayEnvironment: Sendable {
    var transport: any PlayTransport
    var dialer: any PlaySocketDialer
    var time: any PlayTime

    static func live() -> PlayEnvironment {
        PlayEnvironment(transport: URLSessionTransport(), dialer: URLSessionDialer(), time: SystemTime())
    }
}
