import Foundation
import OnvoPlay

/// Tells a game page that its creator released a new version.
extension GamesAPI {
    /// Ends only with the task that reads it. The first notice is the version that is live
    /// now, and the same one can come again after a reconnect: compare it with the one on screen.
    func releases(of game: String, transport: any EventStreamTransport,
                  sleep: @escaping Sleep = Pause.real) -> AsyncStream<ReleaseNotice> {
        let stream = EventStream(client: client, transport: transport, limit: 1024, sleep: sleep)
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let reader = Task { @MainActor in
                while !Task.isCancelled {
                    var floor: Duration?
                    do {
                        // A sign of life comes every 25 seconds.
                        try await stream.read(.get("games/\(game)/updates", auth: .none), silence: .seconds(65)) { message in
                            if case .event(let event) = message,
                               let notice = try? JSONDecoder().decode(ReleaseNotice.self, from: Data(event.data.utf8)) {
                                continuation.yield(notice)
                            }
                            return nil
                        }
                    } catch EventStream.Ending.refused(_, let retryAfter) {
                        floor = retryAfter
                    } catch {
                        // Also when the game is not live: it may be again.
                    }
                    // Nobody is in a hurry here, and a popular game has many open pages.
                    try? await sleep(max(.seconds(30) * Double.random(in: 1...2), floor ?? .zero))
                }
            }
            continuation.onTermination = { _ in reader.cancel() }
        }
    }

    #if !canImport(FoundationNetworking)
    func releases(of game: String) -> AsyncStream<ReleaseNotice> {
        releases(of: game, transport: URLSessionEventTransport())
    }
    #endif
}
