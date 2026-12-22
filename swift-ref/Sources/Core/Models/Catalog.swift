import Foundation

enum CatalogKind: String, Sendable, CaseIterable {
    case movie, tv, song

    var path: String { self == .song ? "media/spotify/search" : "media/movies/search" }
}

struct MediaReference: Encodable, Sendable, Equatable {
    let type: String
    let id: String
    let kind: String?
}

/// Search results are used locally. Only the reference goes into a publish request.
struct CatalogItem: Decodable, Sendable, Identifiable {
    let id: String
    let title: String
    let artist: String?
    let year: Int?
    let imageUrl: String?
    let posterUrl: String?
    let kind: String?

    var reference: MediaReference {
        if let kind { return MediaReference(type: "movie", id: id, kind: kind) }
        return MediaReference(type: "song", id: id, kind: nil)
    }
    var subtitle: String? { artist ?? year.map { String($0) } }
}
