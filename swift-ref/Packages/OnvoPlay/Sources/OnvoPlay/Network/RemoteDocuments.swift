import Foundation

/// Documents behind the play service. Everything is checked here first, with the same
/// answers as the service, so a mistake in a game costs no request.
struct RemoteDocuments: DocumentStore {
    typealias Request = @Sendable (_ suffix: String, _ method: String, _ body: RawJSON?) async throws -> RawJSON

    var isReadOnly = false
    let request: Request

    func list() async throws -> [DocumentMeta] {
        struct Listing: Decodable { let items: [DocumentMeta] }
        return try await request("", "GET", nil).decoded(as: Listing.self).items
    }

    func get(_ key: String) async throws -> StoredDocument? {
        try DocumentRules.check(key: key)
        let answer = try await request("/" + key, "GET", nil)
        guard let slices = try? JSONSlices(answer), let document = slices["document"] else { throw PlayError.serviceUnavailable }
        guard document != .null else { return nil }
        guard let value = try? JSONSlices(document)["value"] else { throw PlayError.serviceUnavailable }
        return StoredDocument(meta: try document.decoded(), value: value)
    }

    func set(_ key: String, _ value: RawJSON, revision: String?) async throws -> DocumentMeta {
        try checkWritable()
        try DocumentRules.check(key: key)
        if let revision { try DocumentRules.check(revision: revision) }
        _ = try DocumentRules.bytes(of: value)
        let body = RawJSON.object([("value", value), ("revision", revision.map { RawJSON($0) } ?? .null)])
        return try await request("/" + key, "PUT", body).decoded()
    }

    func delete(_ key: String, revision: String) async throws {
        try checkWritable()
        try DocumentRules.check(key: key)
        try DocumentRules.check(revision: revision)
        _ = try await request("/" + key, "DELETE", RawJSON.object([("revision", RawJSON(revision))]))
    }

    private func checkWritable() throws {
        guard !isReadOnly else { throw PlayError("forbidden") }
    }
}
