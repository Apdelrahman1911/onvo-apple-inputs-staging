import Foundation

enum CatalogKind: String, Sendable, CaseIterable {
    case movie, tv, song

    var path: String { self == .song ? "media/spotify/search" : "media/movies/search" }
}

/// A film, a series or a song in a publish request. The server looks the rest up itself.
struct MediaReference: Encodable, Sendable, Equatable {
    let type: String
    let id: String
    let kind: String?
}

struct CatalogItem: Decodable, Sendable, Identifiable, Equatable {
    let id: String
    let title: String
    let artist: String?
    let album: String?
    let year: Int?
    let overview: String?
    let imageUrl: String?
    let posterUrl: String?
    let previewUrl: String?
    let durationMs: Int?
    /// "movie" or "tv". Songs have none.
    let kind: String?

    var picture: String? { posterUrl ?? imageUrl }
    var subtitle: String? { artist ?? year.map { String($0) } }

    var reference: MediaReference {
        if let kind { return MediaReference(type: "movie", id: id, kind: kind) }
        return MediaReference(type: "song", id: id, kind: nil)
    }
}
