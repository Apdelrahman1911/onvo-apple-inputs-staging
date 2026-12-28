import Foundation

/// The first version of a project. Everything in it can be changed later, except the ID.
struct NewGame: Encodable, Sendable {
    let id: String
    let listing: GameManifest

    init(_ listing: GameManifest) {
        id = GameID.new(title: listing.title)
        self.listing = listing
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: ListingKeys.self)
        try c.encode(id, forKey: .game)
        try listing.encode(into: &c, comparedTo: nil)
    }
}

/// One image of a listing in its new order.
enum GameImage: Encodable, Sendable, Hashable {
    /// Its place in the images that the server has now.
    case existing(Int)
    case uploaded(fileID: String)

    private enum CodingKeys: String, CodingKey { case existing, fileID = "file_id" }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .existing(let index): try c.encode(index, forKey: .existing)
        case .uploaded(let id): try c.encode(id, forKey: .fileID)
        }
    }
}

/// An edit of a listing. It sends only what changed, so that an option which this version
/// of the app does not know keeps its value.
struct GameEdit: Encodable, Sendable {
    let base: GameDraft
    var listing: GameManifest
    /// All images in their new order, or nil to leave them alone.
    var gallery: [GameImage]?

    init(_ draft: GameDraft) {
        base = draft
        listing = draft.manifest
    }

    /// The server refuses an edit that changes nothing.
    var isEmpty: Bool { gallery == nil && listing.isSameListing(as: base.manifest) }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: ListingKeys.self)
        // Refused with 409 when the project was edited somewhere else since it was read.
        try c.encode(base.updatedAt, forKey: .expectedUpdate)
        try listing.encode(into: &c, comparedTo: base.manifest)
        try c.encodeIfPresent(gallery, forKey: .gallery)
    }
}

private enum ListingKeys: String, CodingKey {
    case game, title, description, category, online, capacity, guests, player, translations, languages, gallery
    case minPlayers = "min_players", pointerLock = "pointer_lock", defaultLocale = "default_locale"
    case expectedUpdate = "expected_update"
}

private struct PlayerBody: Encodable {
    let layout: String
    let orientation: String
    let room_start: String
}

private extension GameManifest {
    func isSameListing(as other: GameManifest) -> Bool {
        var copy = self
        copy.images = other.images
        return copy == other
    }

    func encode(into c: inout KeyedEncodingContainer<ListingKeys>, comparedTo old: GameManifest?) throws {
        func add<Value: Encodable & Equatable>(_ path: KeyPath<GameManifest, Value>, _ key: ListingKeys) throws {
            let value = self[keyPath: path]
            if old?[keyPath: path] != value { try c.encode(value, forKey: key) }
        }
        // The three texts belong together: a new main language moves them.
        let isMoved = old.map { $0.defaultLocale != defaultLocale } ?? true
        if isMoved || old?.title != title { try c.encode(title, forKey: .title) }
        if isMoved || old?.description != description { try c.encode(description, forKey: .description) }
        if isMoved || old?.translations != translations { try c.encode(translations, forKey: .translations) }
        if isMoved { try c.encode(defaultLocale, forKey: .defaultLocale) }

        if old?.category != category { try c.encode(category, forKey: .category) }
        try add(\.online, .online)
        try add(\.capacity, .capacity)
        try add(\.minPlayers, .minPlayers)
        try add(\.guests, .guests)
        try add(\.pointerLock, .pointerLock)
        try add(\.languages, .languages)
        if old?.player != player {
            // Room data is part of the game's code. The server keeps it when it is left out.
            try c.encode(PlayerBody(layout: player.layout.rawValue, orientation: player.orientation.rawValue,
                                    room_start: player.roomStart.rawValue), forKey: .player)
        }
    }
}

extension GameManifest {
    /// Why the server would refuse the listing. Publishing checks more.
    enum Problem: Hashable, Sendable {
        case title(language: String), description(language: String), capacity, minPlayers
    }

    var problems: [Problem] {
        var found: [Problem] = []
        let texts = [(defaultLocale, GameText(title: title, description: description))]
            + translations.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        for (language, text) in texts {
            // Outer spaces count here: the server checks before it trims.
            if !text.title.fits(GameLimits.title) || text.title.apiLength > GameLimits.title { found.append(.title(language: language)) }
            if text.description.apiLength > GameLimits.description { found.append(.description(language: language)) }
        }
        if !(online ? GameLimits.onlineCapacity : GameLimits.seats).contains(capacity) { found.append(.capacity) }
        if !(1...(online ? max(capacity, 1) : 1)).contains(minPlayers) { found.append(.minPlayers) }
        return found
    }
}
