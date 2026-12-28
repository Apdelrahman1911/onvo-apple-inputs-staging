import Foundation

/// The film, show or song a person picked, small enough to keep in a draft.
struct CatalogPick: Codable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String?
    let picture: String?
    let kind: Kind

    enum Kind: String, Codable, Sendable { case movie, tv, song }

    var reference: MediaReference {
        kind == .song ? MediaReference(type: "song", id: id, kind: nil)
            : MediaReference(type: "movie", id: id, kind: kind.rawValue)
    }
}

extension CatalogPick {
    init(_ item: CatalogItem) {
        self.init(id: item.id, title: item.title, subtitle: item.subtitle, picture: item.picture,
                  kind: item.kind.flatMap(Kind.init) ?? .song)
    }
}

/// `GameRef` reads what the server sends. This is the same card in a file of ours.
struct SavedGame: Codable, Equatable, Sendable {
    let id: String
    let kind: GameShareKind
    let version: Int?
    let room: String?
    let shot: Int
    let title: String?
    let image: String?
    let creator: String?

    init(_ ref: GameRef) {
        id = ref.id
        kind = ref.kind
        version = ref.version
        room = ref.room
        shot = ref.shot
        title = ref.title
        image = ref.image
        creator = ref.creator
    }

    var ref: GameRef {
        GameRef(id: id, kind: kind, version: version, room: room, shot: shot, title: title, image: image, creator: creator)
    }
}

extension GameRef {
    /// What a publish request says about the card in the composer.
    var draftShare: GameShare {
        GameShare(id: id, kind: kind, room: kind == .room ? room : nil, shot: shot > 0 ? shot : nil)
    }
}
