import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import OnvoPlay

/// Opens the long answer of an event route. Tests replace it with a script.
protocol EventStreamTransport: Sendable {
    /// Returns as soon as the headers are there. Ending or dropping `bytes` closes the connection.
    func open(_ request: URLRequest) async throws -> EventStreamAnswer
}

struct EventStreamAnswer: Sendable {
    let http: HTTPURLResponse
    /// The body in the portions in which it arrives.
    let bytes: AsyncThrowingStream<[UInt8], any Error>

    /// The whole body, for a refusal. Anything longer than an error message is cut.
    func body(limit: Int = 64 * 1024) async throws -> Data {
        var data = Data()
        for try await portion in bytes {
            data.append(contentsOf: portion)
            if data.count >= limit { break }
        }
        return data
    }
}

#if !canImport(FoundationNetworking)
/// A session of its own: the one for requests ends every answer after 30 seconds.
struct URLSessionEventTransport: EventStreamTransport {
    private static let session = URLSession(configuration: APIClient.sessionConfiguration(
        // `EventStream` notices silence itself, and much earlier than this.
        idle: 180,
        whole: 24 * 60 * 60
    ))

    func open(_ request: URLRequest) async throws -> EventStreamAnswer {
        let (bytes, response) = try await Self.session.bytes(for: request, delegate: RedirectRefusal())
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let (portions, continuation) = AsyncThrowingStream<[UInt8], any Error>.makeStream()
        let reader = Task {
            var portion: [UInt8] = []
            do {
                for try await byte in bytes {
                    portion.append(byte)
                    // Every event ends with a line ending, so nothing useful waits here. The size
                    // lets the parser refuse a line without an end before it fills the memory.
                    guard byte == 0x0A || byte == 0x0D || portion.count >= 4096 else { continue }
                    continuation.yield(portion)
                    portion.removeAll(keepingCapacity: true)
                }
                if !portion.isEmpty { continuation.yield(portion) }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in
            reader.cancel()
            bytes.task.cancel()
        }
        return EventStreamAnswer(http: http, bytes: portions)
    }
}
#endif
