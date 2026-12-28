/// One storage call of a game. The game names a key and a value; which documents those are
/// is never its choice. Follows player/controllers/storage.js.
struct StorageRequest {
    enum Scope: Equatable {
        /// The player's own documents for this game.
        case own
        /// The creator's documents for everybody.
        case shared
        case room(collection: String)
    }

    private enum Operation {
        case list
        case get(String)
        case set(String, RawJSON, revision: String?)
        case delete(String, revision: String)
    }

    let scope: Scope
    /// The group the game believed to be in.
    let groupScope: String?
    /// Checked only when the request runs, so that every mistake counts against the limit.
    private let fields: JSONSlices

    init(_ payload: RawJSON?) throws {
        guard let payload, let fields = try? JSONSlices(payload) else { throw PlayError("invalid_command") }
        self.fields = fields
        groupScope = fields.string("groupScope")
        let isShared = ["sharedList", "sharedGet"].contains(fields.string("op"))
        if fields.string("scope") == "room" {
            guard !isShared else { throw PlayError("invalid_command") }
            guard let collection = fields.string("collection"), RoomRules.isCollection(collection) else {
                throw PlayError.validationFailed
            }
            scope = .room(collection: collection)
        } else {
            scope = isShared ? .shared : .own
        }
    }

    /// - Parameter store: nil when there is nothing to read, as for shared documents in a preview.
    func run(in store: (any DocumentStore)?, isolation: isolated (any Actor)? = #isolation) async throws -> RawJSON {
        switch try operation() {
        case .list:
            return .array(try await store?.list().map { Self.json($0) } ?? [])
        case .get(let key):
            return try await store?.get(key).map { Self.json($0.meta, value: $0.value) } ?? .null
        case .set(let key, let value, let revision):
            guard let store else { throw PlayError("invalid_command") }
            return Self.json(try await store.set(key, value, revision: revision))
        case .delete(let key, let revision):
            guard let store else { throw PlayError("invalid_command") }
            try await store.delete(key, revision: revision)
            return .object([("ok", RawJSON(true))])
        }
    }

    private func operation() throws -> Operation {
        switch fields.string("op") {
        case "list", "sharedList": .list
        case "get", "sharedGet": .get(try key())
        case "set":
            // Creating needs an explicit null. A forgotten revision must not create anything.
            .set(try key(), try field("value"), revision: try field("revision") == .null ? nil : try revision())
        case "delete": .delete(try key(), revision: try revision())
        default: throw PlayError("invalid_command")
        }
    }

    private func field(_ name: String) throws -> RawJSON {
        guard let value = fields[name] else { throw PlayError.validationFailed }
        return value
    }

    private func key() throws -> String {
        guard let key = fields.string("key") else { throw PlayError.validationFailed }
        try DocumentRules.check(key: key)
        return key
    }

    private func revision() throws -> String {
        guard let revision = fields.string("revision") else { throw PlayError.validationFailed }
        try DocumentRules.check(revision: revision)
        return revision
    }

    private static func json(_ meta: DocumentMeta, value: RawJSON? = nil) -> RawJSON {
        .object([
            ("key", RawJSON(meta.key)),
            ("revision", RawJSON(meta.revision)),
            ("bytes", RawJSON(meta.bytes)),
            ("updated_at", RawJSON(meta.updatedAt)),
            ("owner", meta.owner.map { RawJSON($0) }),
            ("value", value),
        ])
    }
}
