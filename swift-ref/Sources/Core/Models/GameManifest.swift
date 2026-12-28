import Foundation

/// Store genres, in the order the chips show them. `Category` holds the topics of posts.
enum GameCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case adventure, sandbox, action, racing, party, simulation, puzzle, strategy, sports, other

    var id: String { rawValue }
    var titleKey: String { "games.genre." + rawValue }
    /// The name of its shelf in the Store.
    var shelfKey: String { "games.shelf." + rawValue }
}

struct GameText: Codable, Sendable, Hashable {
    var title: String
    var description: String
}

/// How the player presents a game. Missing and unknown values mean the player's default.
struct GamePlayerOptions: Decodable, Sendable, Hashable {
    enum Layout: String, Decodable, Sendable, CaseIterable { case immersive, standard, portrait, minimal }
    enum Orientation: String, Decodable, Sendable, CaseIterable { case any, portrait, landscape }
    /// What a new room starts with: nothing, or a copy of the host's solo save.
    enum RoomStart: String, Decodable, Sendable, CaseIterable { case fresh, solo }

    struct Collection: Decodable, Sendable, Hashable {
        let name: String
        /// owner, all, host, player or group.
        let write: String
    }

    var layout: Layout
    var orientation: Orientation
    var roomStart: RoomStart
    let roomData: [Collection]

    private enum CodingKeys: String, CodingKey { case layout, orientation, roomStart, roomData }

    init(layout: Layout = .immersive, orientation: Orientation = .any, roomStart: RoomStart = .fresh, roomData: [Collection] = []) {
        self.layout = layout
        self.orientation = orientation
        self.roomStart = roomStart
        self.roomData = roomData
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layout = c.read(.layout, or: .immersive)
        orientation = c.read(.orientation, or: .any)
        roomStart = c.read(.roomStart, or: .fresh)
        roomData = c.readList(.roomData)
    }
}

/// What a creator says about a game. Store cards, drafts and builds all carry one.
struct GameManifest: Decodable, Sendable, Hashable {
    var title: String
    var description: String
    /// `other` also stands for a genre this version of the app does not know.
    var category: GameCategory
    /// Has rooms.
    var online: Bool
    var capacity: Int
    var minPlayers: Int
    /// What the creator chose. `Game.allowsGuests` says what it means for a visitor.
    var guests: Bool
    /// Wants a captured mouse. Many of these games work with touch too.
    var pointerLock: Bool
    var player: GamePlayerOptions
    /// The first one is the cover. Can be empty.
    var images: [String]
    /// The language of `title` and `description`. The server leaves it out for English.
    var defaultLocale: String
    /// Other languages only.
    var translations: [String: GameText]
    /// Languages the game itself can be played in. Empty means not stated.
    var languages: [String]

    private enum CodingKeys: String, CodingKey {
        case title, description, category, online, capacity, minPlayers, guests, pointerLock, player, images
        case defaultLocale, translations, languages
    }

    /// A new project, with the settings the server would choose.
    init(title: String = "", description: String = "", category: GameCategory = .other, language: String = "en") {
        self.title = title
        self.description = description
        self.category = category
        online = true
        capacity = 8
        minPlayers = 1
        guests = true
        pointerLock = false
        player = GamePlayerOptions()
        images = []
        defaultLocale = language
        translations = [:]
        languages = []
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        description = c.read(.description, or: "")
        category = c.read(.category, or: .other)
        online = try c.decode(Bool.self, forKey: .online)
        capacity = try c.decode(Int.self, forKey: .capacity)
        minPlayers = c.read(.minPlayers, or: 1)
        guests = c.read(.guests, or: false)
        pointerLock = c.read(.pointerLock, or: false)
        player = c.read(.player, or: GamePlayerOptions())
        images = c.readList(.images)
        defaultLocale = c.read(.defaultLocale, or: "en")
        translations = c.read(.translations, or: [:])
        languages = c.readList(.languages)
    }

    var cover: String? { images.first }
    var isMultiplayer: Bool { online && capacity > 1 }
    /// Can not be played alone, so nothing may offer that.
    var needsOthers: Bool { minPlayers > 1 }

    /// A miss means that the main text is all there is.
    func text(in language: String) -> GameText {
        translations[language] ?? GameText(title: title, description: description)
    }
}
