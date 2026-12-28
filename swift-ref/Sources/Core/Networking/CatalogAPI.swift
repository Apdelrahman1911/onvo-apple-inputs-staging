import Foundation

/// Films, series and songs to attach to a post.
struct CatalogAPI: Sendable {
    let client: APIClient

    /// Needs two characters. 503 when the server has no access to the catalogue.
    func search(_ kind: CatalogKind, _ query: String) async throws -> [CatalogItem] {
        try await client.array(.get(kind.path, query: ["q": query, "kind": kind == .song ? nil : kind.rawValue])).items
    }

    func item(_ kind: CatalogKind, id: String) async throws -> CatalogItem {
        try await client.request(kind == .song
            ? .get("media/spotify/tracks/\(id)")
            : .get("media/movies/\(id)", query: ["kind": kind.rawValue]))
    }
}
