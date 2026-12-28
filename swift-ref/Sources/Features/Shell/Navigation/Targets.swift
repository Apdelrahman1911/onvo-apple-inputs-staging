import Foundation

// What a screen needs to open. Each one can carry what the tapped card already knows,
// so the next screen paints at once. Only the IDs decide whether two targets are the same.

struct GameTarget: Hashable, Identifiable {
    /// Where the page scrolls to, or what it does, once it is there.
    enum Focus: Hashable {
        case ratings
        case replies(comment: String?)
        /// Starts the game as soon as the card is loaded: a play link, or the way back from sign-in.
        case play
    }

    let id: String
    var card: Game?
    var focus: Focus?
    /// The cover that was tapped, for the zoom transition. The same game can be on
    /// screen several times, so this names the place too, such as "featured/mosslight".
    var source: String?

    init(id: String, card: Game? = nil, focus: Focus? = nil, source: String? = nil) {
        self.id = id
        self.card = card
        self.focus = focus
        self.source = source
    }

    init(_ game: Game, focus: Focus? = nil, source: String? = nil) {
        self.init(id: game.id, card: game, focus: focus, source: source)
    }

    static func == (a: GameTarget, b: GameTarget) -> Bool {
        a.id == b.id && a.focus == b.focus && a.source == b.source
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(focus)
    }
}

struct RoomTarget: Hashable, Identifiable {
    let id: String
    let game: GameTarget
    /// What a list, a card or a profile already showed.
    var room: Room?
    var people: [RoomFace]?

    static func == (a: RoomTarget, b: RoomTarget) -> Bool { a.id == b.id && a.game.id == b.game.id }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(game.id)
    }
}

struct ProfileTarget: Hashable {
    /// A username, or an account ID.
    let handle: String
    var author: Author?
    var section: AppLink.ProfileSection?
    /// Opens with the anonymous question box ready to type.
    var asks = false
    /// Starts this story once the profile is there.
    var story: String?

    static func == (a: ProfileTarget, b: ProfileTarget) -> Bool {
        a.handle == b.handle && a.section == b.section && a.asks == b.asks && a.story == b.story
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(handle)
        hasher.combine(section)
        hasher.combine(asks)
    }
}

/// The other person in a direct conversation. A link only knows the name, a push may
/// only know the ID.
struct ChatPeer: Hashable {
    let handle: String
    var author: Author?

    static func == (a: ChatPeer, b: ChatPeer) -> Bool { a.handle == b.handle }
    func hash(into hasher: inout Hasher) { hasher.combine(handle) }
}

struct StoryTarget: Hashable, Identifiable {
    let id: String
    /// The stories to go on with, in the order of the row that was tapped. Nil is everything of this person,
    /// beginning with this story. Empty is the same, but it begins with the first one that was not seen.
    var order: [String]?
    /// Whose profile helps when the story is gone.
    var owner: String?
    var panel: AppLink.StoryPanel?
}

struct ProjectTarget: Hashable {
    let id: String
    var section: AppLink.ProjectSection?
    /// Opens the preview of this version.
    var version: Int?
}

/// The room an invitation leads to.
struct GameShareRoom: Hashable {
    let id: String
    let name: String
}

struct ReportTarget: Hashable {
    /// Games and their replies have an endpoint of their own.
    enum Kind: String, Hashable { case message, user, story, post, game }

    let kind: Kind
    let id: String
}
