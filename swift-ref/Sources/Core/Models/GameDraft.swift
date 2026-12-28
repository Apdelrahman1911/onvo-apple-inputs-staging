import Foundation

/// The Store review of one immutable build.
struct GameReview: Decodable, Sendable, Hashable {
    enum Decision: String, Sendable, Decodable { case pending, approved, changesRequested = "changes_requested" }

    /// One thing to fix: `title`, `description`, `cover` or the files, which are called `archive`
    /// or, on older servers, `bundle`. A text of a translation has the language in front, as in `ar.title`.
    struct Issue: Hashable, Sendable, Identifiable {
        let id: String
        let field: String
        let language: String?

        init(_ raw: String) {
            id = raw
            let parts = raw.split(separator: ".", maxSplits: 1).map(String.init)
            field = parts.last ?? raw
            language = parts.count == 2 ? parts[0] : nil
        }
    }

    let version: Int
    /// Nil for a decision this version of the app does not know. It is not an approval.
    let decision: Decision?
    let issues: [Issue]
    let reviewedAt: Date?
    let submittedAt: Date?
    let note: String?

    private enum CodingKeys: String, CodingKey { case version, decision, issues, reviewedAt, submittedAt, note }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decode(Int.self, forKey: .version)
        decision = c.read(.decision)
        issues = c.readList(.issues, of: String.self).map(Issue.init)
        reviewedAt = c.readDate(.reviewedAt)
        submittedAt = c.readDate(.submittedAt)
        note = c.read(.note)
    }
}

/// A private address that plays one build without the Store.
struct GamePlayLink: Decodable, Sendable, Hashable {
    /// `link_` and 40 hex digits. Works as a game ID for the page, the player and rooms.
    let id: String
    let version: Int
    let guests: Bool
}

/// A creator's project: the listing as it would be published next, and what is out now.
///
/// Answers to edits and to publishing leave out `playLink` and `draftChanged`, so read the
/// project again after them.
@dynamicMemberLookup
struct GameDraft: Decodable, Sendable, Hashable, Identifiable {
    /// `game` in the API.
    let id: String
    var manifest: GameManifest
    /// The number of the newest build, 0 before the first upload.
    let latest: Int
    /// The build in the Store. Nil while the game is not published.
    let live: Int?
    /// Exactly as the server wrote it, because an edit has to send it back.
    let updatedAt: String
    let latestReview: GameReview?
    let liveReview: GameReview?
    let playLink: GamePlayLink?
    /// The listing was edited after the newest build. Nil when the server does not say.
    let draftChanged: Bool?
    let galleryLimit: Int?
    /// After publishing: how many people in rooms were told about the new version.
    let notified: Int?
    let pageUrl: URL?

    private enum CodingKeys: String, CodingKey {
        case id = "game"
        case latest, live, updatedAt, latestReview, liveReview, playLink, draftChanged, galleryLimit, notified, pageUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        manifest = try GameManifest(from: decoder)
        latest = try c.decode(Int.self, forKey: .latest)
        live = c.read(.live)
        updatedAt = try c.decode(String.self, forKey: .updatedAt)
        latestReview = c.read(.latestReview)
        liveReview = c.read(.liveReview)
        playLink = c.read(.playLink)
        draftChanged = c.read(.draftChanged)
        galleryLimit = c.read(.galleryLimit)
        notified = c.read(.notified)
        pageUrl = c.read(.pageUrl)
    }

    subscript<Value>(dynamicMember path: KeyPath<GameManifest, Value>) -> Value { manifest[keyPath: path] }

    var isPublished: Bool { live != nil }
}

/// One uploaded version, with the listing it was uploaded with.
@dynamicMemberLookup
struct GameBuild: Decodable, Sendable, Hashable, Identifiable {
    let game: String
    let version: Int
    let sha256: String
    let createdAt: Date?
    let manifest: GameManifest
    let review: GameReview?

    private enum CodingKeys: String, CodingKey { case game, version, sha256, createdAt, review }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        game = try c.decode(String.self, forKey: .game)
        version = try c.decode(Int.self, forKey: .version)
        sha256 = try c.decode(String.self, forKey: .sha256)
        createdAt = c.readDate(.createdAt)
        manifest = try GameManifest(from: decoder)
        review = c.read(.review)
    }

    subscript<Value>(dynamicMember path: KeyPath<GameManifest, Value>) -> Value { manifest[keyPath: path] }

    /// Unique inside one project.
    var id: Int { version }
}

/// Who would notice a new release. Nil means that the room service did not answer.
struct GameImpact: Decodable, Sendable, Hashable {
    /// Send it back when publishing, so that nobody else's release is overwritten.
    let live: Int?
    let players: Int?
    let rooms: Int?
}
