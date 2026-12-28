import Foundation
import Observation
import OnvoPlay

/// Reads the public stream with the live version of a game, until the connection ends. The
/// first message is the current state, so a game opened from an old card also learns about
/// its successor.
typealias ReleaseStream = @MainActor (_ game: String, _ onNotice: @MainActor (ReleaseNotice) -> Void) async throws -> Void

/// Knows when a newer build of the running game is live. In a room the room's own socket
/// says so. Outside of one, a quiet stream does.
@MainActor @Observable
final class ReleaseWatcher {
    /// What the server gives everybody before a restart.
    private static let fullCountdown: TimeInterval = 15

    private(set) var notice: ReleaseNotice?

    /// The announced restart is due.
    @ObservationIgnored var onRestart: () -> Void = {}
    @ObservationIgnored private let follow: ReleaseStream
    @ObservationIgnored private let time: PlayTime
    @ObservationIgnored private let pauseBetweenStreams: () -> Duration
    @ObservationIgnored private var game: PlayGame?
    @ObservationIgnored private var dismissed: Int?
    @ObservationIgnored private var stream: Task<Void, Never>?
    @ObservationIgnored private var countdown: Task<Void, Never>?

    init(follow: @escaping ReleaseStream, time: PlayTime = .live,
         pauseBetweenStreams: @escaping () -> Duration = { .seconds(.random(in: 30...60)) }) {
        self.follow = follow
        self.time = time
        self.pauseBetweenStreams = pauseBetweenStreams
    }

    /// The build that runs now. Private builds have no releases, so nil ends everything.
    func run(_ game: PlayGame?) {
        stop()
        self.game = game.flatMap { $0.isPreview || $0.version == nil ? nil : $0 }
    }

    /// Streams only while the game runs alone in front of the player.
    func setStreaming(_ wanted: Bool) {
        guard wanted, let game, countdown == nil else {
            stream?.cancel()
            stream = nil
            return
        }
        guard stream == nil else { return }
        stream = Task { [weak self, follow, time, pauseBetweenStreams] in
            // Right after the start a player often enters a room, which needs no stream.
            var pause = Duration.milliseconds(1200)
            while (try? await time.sleep(pause)) != nil, !Task.isCancelled {
                do {
                    try await follow(game.id) { self?.receive($0) }
                } catch EventStream.Ending.noContent {
                    // No longer in the Store, so there will be no newer build either.
                    return
                } catch {
                    // A connection that failed is tried again as slowly as one that ended.
                }
                pause = pauseBetweenStreams()
            }
        }
    }

    func receive(_ new: ReleaseNotice) {
        guard let game, new.version != game.version, countdown == nil else { return }
        guard new.reloadAt != nil else {
            if new.version != dismissed { notice = new }
            return
        }
        // The announced moment is in the time of the server, and the clock of a phone can be off by
        // any amount. The notice arrives at once, and nothing ends on the server at that moment, so
        // everybody gets the full warning from here on.
        let left = Self.fullCountdown
        notice = ReleaseNotice(version: new.version, reloadAt: time.now().addingTimeInterval(left).milliseconds)
        countdown = Task { [weak self, time] in
            guard (try? await time.sleep(.seconds(left))) != nil, !Task.isCancelled else { return }
            self?.onRestart()
        }
        setStreaming(false)
    }

    /// Later. A restart that is already announced can not be put off.
    func dismiss() {
        guard let notice, notice.reloadAt == nil else { return }
        dismissed = notice.version
        self.notice = nil
    }

    static func stream(from api: OnvoAPI) -> ReleaseStream {
        { game, onNotice in
            let events = EventStream(client: api.client, transport: URLSessionEventTransport())
            // The server sends a comment every 25 seconds.
            try await events.read(.get("games/\(game)/updates", auth: .none), silence: .seconds(60)) { output in
                if case .event(let event) = output,
                   let notice = try? JSONDecoder().decode(ReleaseNotice.self, from: Data(event.data.utf8)) {
                    onNotice(notice)
                }
                return nil
            }
        }
    }

    func stop() {
        game = nil
        stream?.cancel()
        stream = nil
        countdown?.cancel()
        countdown = nil
        notice = nil
    }
}
