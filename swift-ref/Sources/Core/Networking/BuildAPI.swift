import Foundation
import OnvoPlay

/// A creator's projects: the listing, the uploaded builds, the check and the release.
///
/// The way into the Store is `create`, `upload`, `review` and `publish`.
struct BuildAPI: Sendable {
    let client: APIClient

    enum State: String, Sendable, CaseIterable { case published, unpublished }

    // MARK: Projects

    func projects(_ state: State? = nil, limit: Int = GamesAPI.pageSize, offset: Int = 0) async throws -> Page<GameDraft> {
        try await client.request(Self.mine(state, limit: limit, offset: offset))
    }

    func source(_ state: State? = nil) -> PageSource<GameDraft> {
        .offset(client) { Self.mine(state, limit: GamesAPI.pageSize, offset: $0) }
    }

    private static func mine(_ state: State?, limit: Int, offset: Int) -> Endpoint {
        .get("games/mine", query: ["state": state?.rawValue, "limit": String(limit), "offset": String(offset)], cache: offset == 0)
    }

    func project(_ game: String) async throws -> GameDraft {
        try await client.request(.get("games/\(game)/draft", cache: true))
    }

    func create(_ game: NewGame) async throws -> GameDraft {
        try await client.request(.post("games", body: game))
    }

    /// A 409 means that the project was edited somewhere else: read it again.
    func update(_ edit: GameEdit) async throws -> GameDraft {
        guard !edit.isEmpty else { return edit.base }
        return try await client.request(.patch("games/\(edit.base.id)", body: edit))
    }

    // MARK: Builds

    func builds(_ game: String) -> PageSource<GameBuild> {
        .offset(client) { offset in
            .get("games/\(game)/builds", query: ["limit": String(GamesAPI.pageSize), "offset": String(offset)], cache: offset == 0)
        }
    }

    /// One build with its files, for the private preview.
    func package(_ game: String, version: Int) async throws -> GamePackage {
        try await client.request(.get("games/\(game)/builds/\(version)"))
    }

    /// Whether this server takes builds as an archive on the CDN. Nil when it does not say.
    ///
    /// The question has nothing in it. A server that knows the address refuses that before it
    /// looks at any game. An older one does not know the address.
    func takesArchives() async -> Bool? {
        struct Nothing: Encodable {}
        do {
            try await client.send(.post("games/new/builds/upload", body: Nothing()))
            return true
        } catch {
            switch (error as? APIError)?.httpStatus {
            case 422: return true
            case 404: return false
            default: return nil
            }
        }
    }

    /// Permission to send one archive to the CDN. The same archive gets the same upload again.
    /// Answers 404 when the game is not theirs, and on servers that do not know archives.
    func permit(_ package: PackedGame, game: String) async throws -> GameUploadPermit {
        try await client.request(.post("games/\(game)/builds/upload", body: GameDeclaration(package)))
    }

    /// Makes a new build out of an archive that arrived, with the listing as it is now.
    /// Safe to repeat: the same archive with the same listing is the same build.
    func commit(_ package: PackedGame, upload: String, game: String) async throws -> GameBuild {
        let body = FinishedGameUpload(upload: .init(declaration: GameDeclaration(package), id: upload, key: package.key))
        return try await client.request(.post("games/\(game)/builds", body: body).slow())
    }

    /// Makes a new build on a server that does not know archives. Every request that arrives
    /// makes one, so never repeat it without looking.
    func upload(_ files: GameUpload, game: String) async throws -> GameBuild {
        try await client.request(.post("games/\(game)/builds", body: files))
    }

    /// Makes a new build out of the files of an older one, with the listing as it is now.
    func reuse(_ version: Int, game: String) async throws -> GameBuild {
        try await client.request(.post("games/\(game)/builds/reuse", body: Version(version: version)))
    }

    // MARK: Release

    func review(_ version: Int, game: String) async throws -> GameReview {
        try await client.request(.post("games/\(game)/review", body: Version(version: version)))
    }

    /// Who is playing right now.
    func impact(_ game: String) async throws -> GameImpact {
        try await client.request(.get("games/\(game)/impact"))
    }

    /// What people in rooms get when a new version comes out.
    enum UpdateNotice: String, Encodable, Sendable {
        /// They can finish and change when they want.
        case notify
        /// Their game restarts after a countdown.
        case reload
    }

    /// `expecting` is the version that is live now, from the project or `impact`. A 409 means
    /// that something else was published since, that a release is still running, or that the
    /// check of this build asks for changes. Read the project again: its review tells which.
    func publish(_ version: Int, game: String, expecting live: Int?, notice: UpdateNotice = .notify) async throws -> GameDraft {
        try await client.request(Self.publishing(version, game: game, expecting: live, notice: notice))
    }

    /// The server puts all files on the edge before it answers.
    static func publishing(_ version: Int, game: String, expecting live: Int?, notice: UpdateNotice) -> Endpoint {
        .post("games/\(game)/publish", body: Publish(version: version, expectedLive: live, onUpdate: notice)).slow()
    }

    func unpublish(_ game: String) async throws -> GameDraft {
        try await client.request(.post("games/\(game)/unpublish"))
    }

    /// Makes the private link, or moves it to another build.
    func setPlayLink(_ version: Int, game: String) async throws -> GamePlayLink {
        try await client.request(.post("games/\(game)/play-link", body: Version(version: version)))
    }

    func removePlayLink(_ game: String) async throws {
        try await client.send(.delete("games/\(game)/play-link"))
    }

    private struct Version: Encodable { let version: Int }

    private struct Publish: Encodable {
        let version: Int
        let expectedLive: Int?
        let onUpdate: UpdateNotice

        private enum CodingKeys: String, CodingKey { case version, expectedLive, onUpdate }

        /// `null` says that nothing is live. Leaving it out would switch the check off.
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(version, forKey: .version)
            try c.encode(expectedLive, forKey: .expectedLive)
            try c.encode(onUpdate, forKey: .onUpdate)
        }
    }
}
