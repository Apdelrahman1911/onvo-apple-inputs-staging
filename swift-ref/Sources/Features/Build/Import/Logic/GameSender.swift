import Foundation

/// Makes drafts, and sends builds to servers that do not know archives. Those can not recognize a
/// repeated upload: every request that arrives makes a version. So a lost answer leads to a look
/// at the project, never to a second upload.
struct GameSender: Sendable {
    /// What a project looked like right before an upload, to tell afterwards whether it arrived.
    struct Attempt: Sendable, Equatable {
        let game: String
        let latest: Int
        /// The listing that the new build freezes.
        let manifest: GameManifest
    }

    enum Outcome: Sendable, Equatable {
        case sent(GameBuild)
        /// The answer got lost, but the build is there.
        case found(GameBuild)
        /// The answer got lost and there is no build. It can be sent again.
        case lost
        /// The answer got lost and the project could not be read. Look again before sending.
        case unknown
    }

    let api: OnvoAPI
    var sleep: Sleep = Pause.real

    // MARK: Drafts

    /// The ID was chosen on this phone, so asking twice can not make two games.
    func create(_ game: NewGame) async throws -> GameDraft {
        do {
            return try await api.build.create(game)
        } catch let error as APIError where Self.isUnclear(error) || error.httpStatus == 409 {
            do {
                // Ours from an earlier request, or made by an agent that got this ID.
                return try await draft(game.id)
            } catch let other as APIError where other.httpStatus == 404 {
                guard Self.isUnclear(error) else { throw error }
                return try await api.build.create(game)
            } catch let other where !(other is CancellationError) {
                throw error
            }
        }
    }

    /// Straight from the server. The offline copy would answer as if nothing had happened.
    func draft(_ game: String) async throws -> GameDraft {
        try await api.client.request(.get("games/\(game)/draft"))
    }

    // MARK: Builds

    func attempt(_ game: String) async throws -> Attempt {
        let draft = try await draft(game)
        return Attempt(game: game, latest: draft.latest, manifest: draft.manifest)
    }

    /// - Parameter onDoubt: the connection is gone and the search begins.
    func send(_ files: GameUpload, _ attempt: Attempt, onDoubt: @Sendable () async -> Void = {}) async throws -> Outcome {
        do {
            return .sent(try await api.build.upload(files, game: attempt.game))
        } catch let error as APIError where Self.isUnclear(error) {
            await onDoubt()
            return try await search(for: attempt)
        }
    }

    /// Looks for the build several times, because the server may still be working on it.
    func search(for attempt: Attempt) async throws -> Outcome {
        var hasRead = false
        for pause in [Duration.zero, .seconds(3), .seconds(8)] {
            if pause > .zero { try await sleep(pause) }
            do {
                if let build = try await find(attempt) { return .found(build) }
                hasRead = true
            } catch let error as APIError {
                guard Self.isUnclear(error) || error.httpStatus == 429 else { throw error }
                hasRead = false
            }
        }
        return hasRead ? .lost : .unknown
    }

    /// An agent may have sent a build in the same minute. Ours has the listing it was sent with.
    func find(_ attempt: Attempt) async throws -> GameBuild? {
        guard try await draft(attempt.game).latest > attempt.latest else { return nil }
        let page: Page<GameBuild> = try await api.client.request(.get("games/\(attempt.game)/builds", query: ["limit": "12", "offset": "0"]))
        return page.items.first { $0.version > attempt.latest && $0.manifest == attempt.manifest }
    }

    /// The request may have arrived, although there is no answer.
    static func isUnclear(_ error: APIError) -> Bool { error.httpStatus == 0 || error.httpStatus >= 500 }
}

extension NewGame {
    /// With an ID that was chosen before, for a second try or because an agent knows it already.
    init(_ listing: GameManifest, id: String) {
        self.id = id
        self.listing = listing
    }
}
