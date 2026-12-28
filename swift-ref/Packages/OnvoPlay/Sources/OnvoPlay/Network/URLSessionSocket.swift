import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct URLSessionDialer: PlaySocketDialer {
    func dial(_ url: URL, subprotocol: String?) -> any PlaySocket {
        URLSessionSocket(url: url, subprotocol: subprotocol)
    }
}

/// `PlaySocket` on the system's WebSocket. Every socket has its own session, which ends
/// with it, so no callback of an old connection can reach a new one.
final class URLSessionSocket: PlaySocket {
    /// A room with every seat taken and a full game state stays far below this.
    private static let maxMessageBytes = 1 << 20
    private static let closeLimit = 5.0

    private let session: URLSession
    private let task: URLSessionWebSocketTask
    private let link: SocketLink
    private let inFlight = Locked(0)
    private let isClosing = Locked(false)

    var events: AsyncStream<SocketEvent> { link.events }
    var bufferedBytes: Int { inFlight.withLock { $0 } }

    init(url: URL, subprotocol: String?) {
        let configuration = URLSessionConfiguration.play()
        // These would also end a quiet connection. The handshake has its own deadline.
        configuration.timeoutIntervalForRequest = 7 * 86_400
        configuration.timeoutIntervalForResource = 7 * 86_400
        link = SocketLink()
        session = URLSession(configuration: configuration, delegate: link, delegateQueue: nil)
        task = session.webSocketTask(with: url, protocols: subprotocol.map { [$0] } ?? [])
        task.maximumMessageSize = Self.maxMessageBytes
        task.priority = URLSessionTask.highPriority
        link.receive(from: task)
        task.resume()
    }

    deinit {
        // A socket that was closed still has its close frame to write.
        if !isClosing.withLock({ $0 }) { session.invalidateAndCancel() }
    }

    func send(_ text: String) {
        send(.string(text), size: text.utf8.count)
    }

    func send(_ bytes: [UInt8]) {
        send(.data(Data(bytes)), size: bytes.count)
    }

    private func send(_ message: URLSessionWebSocketTask.Message, size: Int) {
        inFlight.withLock { $0 += size }
        // A failure also ends the pending receive, which reports the loss.
        task.send(message) { [inFlight] _ in inFlight.withLock { $0 -= size } }
    }

    func ping(_ answer: @escaping @Sendable (Bool) -> Void) {
        task.sendPing { answer($0 == nil) }
    }

    func close(code: Int, reason: String) {
        let isFirst = isClosing.withLock { isClosing in
            defer { isClosing = true }
            return !isClosing
        }
        guard isFirst else { return }
        link.finish()
        task.cancel(with: .init(rawValue: code) ?? .goingAway, reason: Data(reason.utf8))
        session.finishTasksAndInvalidate()
        // On a dead path nobody answers the close frame, and the connection would stay for days.
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + Self.closeLimit) { [session] in
            session.invalidateAndCancel()
        }
    }
}

/// Turns the callbacks of one WebSocket task into a stream of events.
///
/// The end is reported twice: a delegate call has the close code, and the pending receive
/// fails after the last message. They come in no fixed order, so the stream waits for both.
/// Otherwise the last answer of a room, or the reason why it closed, could get lost.
private final class SocketLink: NSObject, URLSessionWebSocketDelegate, Sendable {
    private struct End {
        var close: SocketEvent?
        var isDrained = false
        var isScheduled = false
    }

    private static let patience = 0.25

    let events: AsyncStream<SocketEvent>
    private let output: AsyncStream<SocketEvent>.Continuation
    private let end = Locked(End())

    override init() {
        (events, output) = AsyncStream.makeStream()
    }

    func receive(from task: URLSessionWebSocketTask) {
        task.receive { [weak self, weak task] result in
            guard let self, let task else { return }
            switch result {
            case .success(let message):
                switch message {
                case .string(let text): output.yield(.text(text))
                case .data(let data): output.yield(.binary([UInt8](data)))
                @unknown default: break
                }
                receive(from: task)
            case .failure:
                // Read before the task is cancelled, which may replace the code.
                if task.closeCode != .invalid { closed(task.closeCode, task.closeReason) }
                task.cancel()
                finish { $0.isDrained = true }
            }
        }
    }

    /// Nothing is delivered after this.
    func finish() {
        output.finish()
    }

    private func finish(_ update: (inout End) -> Void) {
        let (isComplete, mustSchedule) = end.withLock { end in
            update(&end)
            let isComplete = end.close != nil && end.isDrained
            defer { end.isScheduled = true }
            return (isComplete, !isComplete && !end.isScheduled)
        }
        if isComplete { return report() }
        if mustSchedule {
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + Self.patience) { self.report() }
        }
    }

    private func report() {
        output.yield(end.withLock { $0.close } ?? .closed(code: 1006, reason: ""))
        output.finish()
    }

    private func closed(_ code: URLSessionWebSocketTask.CloseCode, _ reason: Data?) {
        // Values below 1000 mean that no close frame arrived.
        let event = SocketEvent.closed(code: code.rawValue < 1000 ? 1006 : code.rawValue,
                                       reason: String(decoding: reason ?? Data(), as: UTF8.self))
        finish { $0.close = $0.close ?? event }
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        output.yield(.opened)
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask,
                    didCloseWith closeCode: URLSessionWebSocketTask.CloseCode, reason: Data?) {
        closed(closeCode, reason)
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let task = task as? URLSessionWebSocketTask
        closed(task?.closeCode ?? .invalid, task?.closeReason)
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping RedirectAnswer) {
        completionHandler(nil)
    }
}
