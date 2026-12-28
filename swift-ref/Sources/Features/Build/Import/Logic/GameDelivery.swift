import Foundation
import Observation

/// Brings one checked game to its project, over whatever connection there is, and says how far it is.
@MainActor @Observable
final class GameDelivery {
    enum Step: Equatable {
        case preparing(Double)
        case sending(Double)
        case verifying
        /// To an older server, in one request that tells nothing about its progress.
        case deploying
        /// Its answer got lost. Looking whether the build is there.
        case searching
    }

    /// Why nothing moves at the moment. It goes on by itself.
    enum Rest: Equatable { case offline, unavailable }

    struct Done: Equatable {
        let build: GameBuild
        /// The answer was lost and the build was found afterwards.
        let wasFound: Bool
    }

    enum Failure: Error, Equatable {
        /// To an older server, and it is certain that no build was made.
        case lost
    }

    let game: ImportedGame
    private(set) var step: Step?
    private(set) var rest: Rest?
    /// Whether the server takes archives. Nil until it said something.
    private(set) var takesArchives: Bool?

    @ObservationIgnored private let sender: GameSender
    @ObservationIgnored private let sleep: Sleep
    @ObservationIgnored private let shipment: GameShipment
    /// Set as long as nobody knows whether the files arrived at an older server.
    @ObservationIgnored private var open: GameSender.Attempt?
    @ObservationIgnored private var nap: Task<Void, any Error>?

    /// After these it only looks now and then, so a long outage does not use up the permits of
    /// an hour. The person, the network or coming back to the app make it faster.
    private static let quickTries = 6
    private static let longRest = Duration.seconds(300)

    init(_ game: ImportedGame, api: OnvoAPI, takesArchives: Bool? = nil, cdn: GameCDN = GameCDN(), sleep: @escaping Sleep = Pause.real) {
        self.game = game
        self.takesArchives = takesArchives
        self.sleep = sleep
        sender = GameSender(api: api, sleep: sleep)
        shipment = GameShipment(game, api: api.build, cdn: cdn, sleep: sleep)
    }

    /// Can be called again after an error or a stop.
    func send(to project: String) async throws -> Done {
        defer { (step, rest) = (nil, nil) }
        do {
            if takesArchives != false, let build = try await ship(to: project) {
                takesArchives = true
                return Done(build: build, wasFound: false)
            }
            let wasAsked = takesArchives == nil
            takesArchives = false
            do {
                return try await deploy(to: project)
            } catch let error as APIError where [413, 422].contains(error.httpStatus) && !wasAsked {
                // A new server may have come since it was asked. It refuses the old form.
                guard let build = try await ship(to: project) else { throw error }
                takesArchives = true
                return Done(build: build, wasFound: false)
            }
        } catch {
            await shipment.pause()
            throw error
        }
    }

    /// The network is back, or the person: try now instead of later.
    func wake() { nap?.cancel() }

    // MARK: Archive

    /// - Returns: nil when the server does not know archives.
    private func ship(to project: String) async throws -> GameBuild? {
        var pause = Backoff(first: .seconds(3), longest: .seconds(60))
        var reached = 0.0
        while true {
            do {
                return try await follow { [shipment] in try await shipment.send(to: project, report: $0) }
            } catch is GameShipment.NoPermit {
                // Either an older server, or not their game. The project knows, or throws the same.
                _ = try await sender.draft(project)
                await shipment.forget()
                return nil
            } catch {
                try Task.checkCancellation()
                guard let reason = Self.rest(after: error) else { throw error }
                if case .sending(let part) = step, part > reached {
                    reached = part
                    pause.reset()
                }
                rest = reason
                try await nap(pause.failures < Self.quickTries ? pause.next() : Self.longRest)
                rest = nil
            }
        }
    }

    /// Shows the steps in their order. Only the newest one counts, so a fast network does not flood the screen.
    private func follow(_ work: (@escaping @Sendable (GameShipment.Step) -> Void) async throws -> GameBuild) async throws -> GameBuild {
        let (steps, news) = AsyncStream.makeStream(of: GameShipment.Step.self, bufferingPolicy: .bufferingNewest(1))
        let reader = Task {
            for await next in steps {
                let new: Step = switch next {
                case .preparing(let part): .preparing(Self.visible(part))
                case .sending(let part): .sending(Self.visible(part))
                case .verifying: .verifying
                }
                if new != step { step = new }
            }
        }
        let result: Result<GameBuild, any Error>
        do { result = .success(try await work { news.yield($0) }) } catch { result = .failure(error) }
        news.finish()
        await reader.value
        return try result.get()
    }

    /// In half percents. The network counts far smaller parts, and each would draw the screen again.
    private static func visible(_ part: Double) -> Double { (part * 200).rounded(.down) / 200 }

    private func nap(_ duration: Duration) async throws {
        let nap = Task { [sleep] in try await sleep(duration) }
        self.nap = nap
        // It also ends when somebody wakes it up. Only a stop ends the delivery.
        await withTaskCancellationHandler { _ = try? await nap.value } onCancel: { nap.cancel() }
        self.nap = nil
        try Task.checkCancellation()
    }

    /// Trouble that goes away. A refusal does not.
    static func rest(after error: any Error) -> Rest? {
        switch error {
        case GameCDN.Failure.offline: .offline
        case GameCDN.Failure.unavailable: .unavailable
        case let error as APIError where error.httpStatus == 0 && error.rawCode == "network_error": .offline
        case let error as APIError where [500, 502, 504].contains(error.httpStatus): .unavailable
        default: nil
        }
    }

    // MARK: Request

    /// To an older server, which makes a build of every request that arrives.
    private func deploy(to project: String) async throws -> Done {
        // What went to another project says nothing about this one.
        if let open, open.game == project {
            step = .searching
            switch try await sender.search(for: open) {
            case .found(let build), .sent(let build): return finish(build, wasFound: true)
            case .unknown: throw APIError.transport(URLError(.notConnectedToInternet))
            case .lost: self.open = nil
            }
        }
        step = .deploying
        let game = game
        let files = try await Task.detached { try GameUpload(game) }.value
        let attempt = try await sender.attempt(project)
        try Task.checkCancellation()
        open = attempt
        let outcome: GameSender.Outcome
        do {
            outcome = try await sender.send(files, attempt) { [weak self] in await self?.doubt() }
        } catch {
            // A clear refusal made no build. A cancelled request may have.
            if !Task.isCancelled, !(error is CancellationError) { open = nil }
            throw error
        }
        switch outcome {
        case .sent(let build): return finish(build, wasFound: false)
        case .found(let build): return finish(build, wasFound: true)
        case .lost:
            open = nil
            throw Failure.lost
        case .unknown: throw APIError.transport(URLError(.notConnectedToInternet))
        }
    }

    private func finish(_ build: GameBuild, wasFound: Bool) -> Done {
        open = nil
        return Done(build: build, wasFound: wasFound)
    }

    private func doubt() { step = .searching }
}
