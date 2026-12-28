import Foundation

/// What a shared game card is: the game, an invitation to play it, or a seat in a room.
enum GameShareKind: String, Codable, Sendable { case game, invite, room }

/// The game card in the `media` of a post, a story or a message. It is a snapshot: read the
/// live game and room before showing seats or a Join button.
struct GameRef: Decodable, Sendable, Hashable {
    let id: String
    let title: String?
    let image: String?
    /// A username.
    let creator: String?
    let kind: GameShareKind
    /// The release the card was made for. An invitation ends when the game moves on.
    /// Nil for a pasted link, which names no release.
    let version: Int?
    /// Which image of the game it shows.
    let shot: Int
    let room: String?

    private enum CodingKeys: String, CodingKey { case type, id, title, image, subtitle, meta }
    private enum MetaKeys: String, CodingKey { case kind, version, shot, roomId }

    /// Throws for every other kind of media, so try it first and then the generic view.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard try c.decode(String.self, forKey: .type) == "game" else {
            throw DecodingError.dataCorruptedError(forKey: .type, in: c, debugDescription: "Not a game card")
        }
        let meta = try c.nestedContainer(keyedBy: MetaKeys.self, forKey: .meta)
        id = try c.decode(String.self, forKey: .id)
        title = c.readText(.title)
        image = c.readText(.image)
        creator = c.readText(.subtitle)
        // A kind added later still shows its game.
        kind = meta.read(.kind, or: .game)
        version = meta.read(.version)
        shot = meta.read(.shot, or: 0)
        room = meta.readText(.roomId)
    }

    init(id: String, kind: GameShareKind = .game, version: Int? = nil, room: String? = nil, shot: Int = 0,
         title: String? = nil, image: String? = nil, creator: String? = nil) {
        self.id = id
        self.kind = kind
        self.version = version
        self.room = room
        self.shot = shot
        self.title = title
        self.image = image
        self.creator = creator
    }

    /// The card for a composer, before the server has made its own.
    init(_ game: Game, kind: GameShareKind = .game, room: String? = nil, shot: Int = 0) {
        self.init(id: game.id, kind: kind, version: game.version, room: room, shot: shot, title: game.title,
                  image: game.images.indices.contains(shot) ? game.images[shot] : nil, creator: game.creator)
    }
}

/// The `media` to send with a post, a story, a message or a group message.
struct GameShare: Encodable, Sendable, Hashable {
    let id: String
    var kind: GameShareKind = .game
    /// Required for `.room` and refused otherwise. The room must be public and have a free seat.
    var room: String?
    /// Which image of the game to use, 0 to 7. It must exist.
    var shot: Int?

    private enum CodingKeys: String, CodingKey { case type, id, kind, shot, room = "room_id" }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode("game", forKey: .type)
        try c.encode(id, forKey: .id)
        try c.encode(kind, forKey: .kind)
        try c.encodeIfPresent(room, forKey: .room)
        try c.encodeIfPresent(shot, forKey: .shot)
    }
}

/// An ONVO address of a game or a room that somebody pasted.
struct PastedGame: Hashable, Sendable {
    let ref: GameRef

    init?(_ url: URL, site: URL = OnvoConfig.webBaseURL) {
        switch AppLink(url, site: site) {
        case .game(let id):
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let invites = !GameID.isLink(id) && query.contains { $0.name == "invite" && $0.value == "1" }
            ref = GameRef(id: id, kind: invites ? .invite : .game)
        case .play(let id), .createRoom(let id):
            ref = GameRef(id: id)
        case .room(let game, let id):
            ref = GameRef(id: game, kind: .room, room: id)
        default:
            return nil
        }
    }

    /// Composers accept a link only as the last word. The rest stays as the caption.
    static func trailing(in text: String, site: URL = OnvoConfig.webBaseURL) -> (game: PastedGame, caption: String)? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let last = text.split(whereSeparator: \.isWhitespace).last,
              last.lowercased().hasPrefix("http"), let url = URL(string: String(last)),
              let game = PastedGame(url, site: site) else { return nil }
        return (game, String(text.dropLast(last.count)).trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// The card to attach. Nil behind a private link: the server refuses it, so the address
    /// has to stay in the text.
    var share: GameShare? {
        GameID.isLink(ref.id) ? nil : GameShare(id: ref.id, kind: ref.kind, room: ref.room)
    }
}
