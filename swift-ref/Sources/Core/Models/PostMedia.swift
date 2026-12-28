import Foundation

/// The one item attached to a post, answer, comment or question: a game card, a film,
/// a show or a song. The server fills every field, clients only send a reference.
/// An uploaded picture is not here but in `mediaUrl` of the message.
struct PostMedia: Codable, Sendable, Equatable {
    let type: String
    let id: String
    let title: String
    let image: String?
    let backdrop: String?
    /// The artist of a song, the creator of a game.
    let subtitle: String?
    let meta: Meta

    struct Meta: Codable, Sendable, Equatable {
        // Films and shows use `kind` for "movie" and "tv", games for "game", "invite" and "room".
        var kind: String?
        var overview: String?
        var rate: Double?
        var raters: Int?
        var runtime: Int?
        var logo: String?
        var year: Int?
        // Songs. These keys are camelCase on the wire.
        var artist: String?
        var album: String?
        var duration: Int?
        var previewUrl: String?
        var url: String?
        // Games.
        var version: Int?
        var shot: Int?
        var roomId: String?
    }

    /// What the card has to draw.
    enum Content: Equatable, Sendable {
        case game(GameRef)
        case movie, tv, song
    }

    /// Nil for an attachment this build can not show.
    var content: Content? {
        guard !id.isEmpty else { return nil }
        switch type {
        case "game": return game.map(Content.game)
        case "movie": return meta.kind == "tv" ? .tv : .movie
        case "song": return .song
        default: return nil
        }
    }

    /// The game card. A game, an invitation and a room differ in `kind`.
    var game: GameRef? {
        guard type == "game", GameID.isValid(id) else { return nil }
        return GameRef(id: id, kind: meta.kind.flatMap(GameShareKind.init) ?? .game, version: meta.version,
                       room: meta.roomId, shot: meta.shot ?? 0,
                       title: title.isEmpty ? nil : title, image: image, creator: subtitle)
    }
}

extension PostMedia {
    private enum CodingKeys: String, CodingKey { case type, id, title, image, backdrop, subtitle, meta }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = c.read(.type, or: "")
        id = c.readID(.id) ?? ""
        title = c.read(.title, or: "")
        image = c.readText(.image)
        backdrop = c.readText(.backdrop)
        subtitle = c.readText(.subtitle)
        meta = c.read(.meta, or: Meta())
    }
}

extension PostMedia.Meta {
    private enum CodingKeys: String, CodingKey {
        case kind, overview, rate, raters, runtime, logo, year
        case artist, album, duration, previewUrl, url, version, shot, roomId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = c.readText(.kind)
        overview = c.readText(.overview)
        rate = c.readNumber(.rate)
        raters = c.readWhole(.raters)
        runtime = c.readWhole(.runtime)
        logo = c.readText(.logo)
        year = c.readWhole(.year)
        artist = c.readText(.artist)
        album = c.readText(.album)
        duration = c.readWhole(.duration)
        previewUrl = c.readText(.previewUrl)
        url = c.readText(.url)
        version = c.readWhole(.version)
        shot = c.readWhole(.shot)
        roomId = c.readText(.roomId)
    }
}

private extension KeyedDecodingContainer {
    /// Old posts hold text where new ones hold numbers.
    func readNumber(_ key: Key) -> Double? {
        read(key) ?? readText(key).flatMap(Double.init)
    }

    func readWhole(_ key: Key) -> Int? {
        read(key) ?? readNumber(key).flatMap { Int(exactly: $0.rounded(.towardZero)) }
    }
}

extension PostMedia {
    /// Old shape for `MediaEmbed`, which looks fields up by name.
    var legacy: AnyCodable {
        var fields: [String: AnyCodableValue] = ["title": .string(title)]
        fields["image"] = image.map(AnyCodableValue.string)
        fields["subtitle"] = subtitle.map(AnyCodableValue.string)
        if let url = meta.url { fields["meta"] = .object(["url": .string(url)]) }
        return AnyCodable(.object(fields))
    }
}
