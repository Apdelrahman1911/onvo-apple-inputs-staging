import Foundation
import OnvoPlay

/// Everything between the tap and a page: the newest card, the verified game, the document.
struct PlayLauncher: Sendable {
    struct Launch: Sendable {
        let game: Game
        let page: GamePage
        /// There was no connection. The game starts from this device.
        let isOffline: Bool
    }

    let api: OnvoAPI
    let bundles: BundleStore
    /// A private build of the creator. It has no card in the Store.
    let isPreview: Bool

    /// - Parameters:
    ///   - needsCurrent: rooms only accept the current build, so the card has to be fresh.
    ///     Otherwise a stored game starts at once, and the release stream reports a newer one.
    /// - Throws: `PlayFailure`, or `CancellationError`.
    func launch(_ card: Game, needsCurrent: Bool, isSignedIn: Bool,
                willLoad: (@MainActor @Sendable (Game) -> Void)? = nil,
                progress: @escaping @Sendable (Double) -> Void) async throws -> Launch {
        do {
            let (game, isOffline) = try await current(card, needsCurrent: needsCurrent)
            guard isSignedIn || (game.allowsGuests && !isPreview) else { throw PlayFailure.signIn }
            try Task.checkCancellation()
            await willLoad?(game)
            let content = try await content(of: game, progress: progress)
            return Launch(game: game, page: try await page(of: game, content: content), isOffline: isOffline)
        } catch {
            try Task.checkCancellation()
            throw PlayFailure(error)
        }
    }

    /// The card of the game a room went on with. Nobody can take part with another build than the room's.
    func card(of move: RoomMove) async throws -> Game {
        let card = try await api.games.card(move.game, cache: false)
        guard card.version == move.version else { throw PlayError("conflict", status: 409) }
        return card
    }

    /// The document for a game that already ran, or whose room is already open.
    func page(of game: Game, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> GamePage {
        try await page(of: game, content: await content(of: game, progress: progress))
    }

    private func current(_ card: Game, needsCurrent: Bool) async throws -> (Game, isOffline: Bool) {
        if isPreview { return (card, false) }
        let isStored = await bundles.contains(PlayGame(card))
        // The creator can turn a private link off at any time.
        guard needsCurrent || card.isLink || !isStored else { return (card, false) }
        do {
            return (try await api.games.card(card.id, cache: false), false)
        } catch {
            let failure = PlayFailure(error)
            guard isStored, !card.isLink, failure == .offline || failure == .service else { throw error }
            return (card, failure == .offline)
        }
    }

    private func content(of game: Game, progress: @escaping @Sendable (Double) -> Void) async throws -> GameContent {
        if let recorded = try DemoPlay.content(of: game.id) { return recorded }
        let target = PlayGame(game, isPreview: isPreview)
        guard target.isPreview else { return try await bundles.content(for: target, progress: progress) }
        // Private builds are not on the edge. They come inside the answer of the API.
        if let stored = try await bundles.stored(target) { return stored }
        do {
            let package = isPreview ? try await api.build.package(game.id, version: game.version) : try await api.games.package(game.id)
            switch package.delivery {
            case .archive(let archive):
                return try await bundles.content(of: archive, for: target, progress: progress)
            case .bundle(let text):
                let bundle = Data(text.utf8)
                try await bundles.store(bundle, for: target)
                return .bundle(bundle)
            }
        } catch let error as APIError where error.httpStatus == 401 {
            throw PlayFailure.signIn
        }
    }

    /// An older game is megabytes of text that are put together here, so it stays off the main thread.
    private func page(of game: Game, content: GameContent) async throws -> GamePage {
        try await Task.detached(priority: .userInitiated) { [isPreview] in
            try GamePage(content: content, game: PlayGame(game, isPreview: isPreview))
        }.value
    }
}

extension PlayFailure {
    init(_ error: any Error) {
        switch error {
        case let failure as PlayFailure:
            self = failure
        case let error as APIError:
            self.init(status: error.httpStatus == 0 ? nil : error.httpStatus,
                      isOffline: error.httpStatus == 0 && error.rawCode == "network_error")
        case let error as PlayError where error.code == "storage_full":
            self = .storageFull
        case let error as PlayError:
            self.init(status: error.code == "missing" ? 404 : error.status, isOffline: error == .offline || error == .timeout)
        default:
            self = .service
        }
    }

    private init(status: Int?, isOffline: Bool) {
        switch status {
        case 401, 403, 404: self = .missing
        case 451: self = .region
        case nil where isOffline: self = .offline
        default: self = .service
        }
    }
}
