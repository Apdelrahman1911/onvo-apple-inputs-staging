import Foundation

public struct DocumentMeta: Sendable, Hashable, Codable {
    public var key: String
    public var revision: String
    public var bytes: Int
    /// ISO 8601, as the service writes it.
    public var updatedAt: String
    /// The owner of a room document.
    public var owner: String?

    enum CodingKeys: String, CodingKey {
        case key, revision, bytes, owner
        case updatedAt = "updated_at"
    }

    public init(key: String, revision: String, bytes: Int, updatedAt: String, owner: String? = nil) {
        self.key = key
        self.revision = revision
        self.bytes = bytes
        self.updatedAt = updatedAt
        self.owner = owner
    }
}

public struct StoredDocument: Sendable, Equatable {
    public var meta: DocumentMeta
    public var value: RawJSON

    public init(meta: DocumentMeta, value: RawJSON) {
        self.meta = meta
        self.value = value
    }
}

/// Small JSON documents with optimistic revisions. The same rules apply on the device,
/// in the account and in a room: 64 keys, 128 KiB each, 32 levels deep, and 256 KiB together
/// or 1 MiB in a room collection.
public protocol DocumentStore: Sendable {
    func list() async throws -> [DocumentMeta]
    /// Nil when the document does not exist. A stored `null` is a document.
    func get(_ key: String) async throws -> StoredDocument?
    /// A nil revision creates. An existing key needs its current revision, or this throws `conflict`.
    func set(_ key: String, _ value: RawJSON, revision: String?) async throws -> DocumentMeta
    func delete(_ key: String, revision: String) async throws
}

/// The one save slot a game uses when it plays alone.
public protocol SoloSaveStore: Sendable {
    func load() async -> RawJSON?
    func store(_ save: RawJSON) async
    func clear() async
}
