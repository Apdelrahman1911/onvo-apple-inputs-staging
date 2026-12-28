import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Reads a route that sends events, one connection at a time.
///
/// Reconnecting is up to the caller, because only the caller knows what a gap means.
struct EventStream: Sendable {
    /// Why a connection is over. Errors of the network and `APIError` come through as they are.
    enum Ending: Error, Equatable {
        /// The server closed it in good order.
        case closed
        /// There is nothing to watch.
        case noContent
        /// Nothing arrived for too long.
        case silent
        case refused(status: Int, retryAfter: Duration?)
        case notAStream
    }

    let client: APIClient
    let transport: any EventStreamTransport
    /// The largest event, in bytes.
    var limit = 64 * 1024
    var sleep: Sleep = Pause.real

    /// Hands every message to `receive` and never returns normally: it throws the reason for the end.
    ///
    /// `silence` is how long the connection may be quiet, from the first attempt on. `receive`
    /// can return another limit for the time from there. Whatever it throws ends the connection.
    @MainActor
    func read(_ endpoint: Endpoint, silence: Duration,
              _ receive: @MainActor (EventStreamParser.Output) throws -> Duration?) async throws -> Never {
        let (signals, continuation) = AsyncStream<Signal>.makeStream()
        let reader = Task.detached { [self] in await read(endpoint, into: continuation) }
        var timer = SilenceTimer(sleep: sleep, limit: silence, signals: continuation)
        defer {
            reader.cancel()
            timer.stop()
        }

        timer.restart()
        var parser = EventStreamParser(limit: limit)
        for await signal in signals {
            switch signal {
            case .portion(let bytes):
                for message in try parser.feed(bytes) {
                    if let silence = try receive(message) { timer.limit = silence }
                }
                timer.restart()
            case .silence(let round):
                if timer.isCurrent(round) { throw Ending.silent }
            case .ended(let error):
                throw error
            }
        }
        throw CancellationError()
    }

    private enum Signal: Sendable {
        case portion([UInt8])
        case silence(round: Int)
        case ended(any Error)
    }

    private func read(_ endpoint: Endpoint, into signals: AsyncStream<Signal>.Continuation) async {
        do {
            let answer = try await client.open(endpoint, over: transport)
            switch answer.http.statusCode {
            case 200: break
            case 204: throw Ending.noContent
            case let status: throw Ending.refused(status: status, retryAfter: answer.http.retryAfter)
            }
            guard answer.http.value(forHTTPHeaderField: "Content-Type")?.lowercased().hasPrefix("text/event-stream") == true
            else { throw Ending.notAStream }
            for try await portion in answer.bytes { signals.yield(.portion(portion)) }
            throw Ending.closed
        } catch {
            signals.yield(.ended(error))
        }
    }

    /// Starts again with every portion that arrives.
    private struct SilenceTimer {
        let sleep: Sleep
        var limit: Duration
        let signals: AsyncStream<Signal>.Continuation
        private var round = 0
        private var task: Task<Void, Never>?

        init(sleep: @escaping Sleep, limit: Duration, signals: AsyncStream<Signal>.Continuation) {
            self.sleep = sleep
            self.limit = limit
            self.signals = signals
        }

        func isCurrent(_ round: Int) -> Bool { round == self.round }

        mutating func restart() {
            stop()
            round += 1
            task = Task { [sleep, limit, signals, round] in
                guard (try? await sleep(limit)) != nil else { return }
                signals.yield(.silence(round: round))
            }
        }

        func stop() { task?.cancel() }
    }
}

private extension HTTPURLResponse {
    /// Only the form in seconds. ONVO does not send dates.
    var retryAfter: Duration? {
        value(forHTTPHeaderField: "Retry-After").flatMap(Int.init).map { .seconds(min(max($0, 0), 3600)) }
    }
}
