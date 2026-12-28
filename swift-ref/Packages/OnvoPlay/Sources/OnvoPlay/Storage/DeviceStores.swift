import Foundation

/// Documents on this device, with the same revisions and limits as account saves.
/// One file per bucket, replaced atomically.
public actor DeviceDocuments: DocumentStore {
    private let file: DocumentFile
    private let now: @Sendable () -> Date

    /// - Parameter bucket: any name; it separates games, previews and builds from each other.
    public init(directory: URL, bucket: String) {
        self.init(directory: directory, bucket: bucket, now: { Date() })
    }

    init(directory: URL, bucket: String, now: @escaping @Sendable () -> Date) {
        file = DocumentFile(directory: directory, bucket: bucket)
        self.now = now
    }

    public func list() async throws -> [DocumentMeta] {
        try file.read().map(\.meta).sorted { $0.key < $1.key }
    }

    public func get(_ key: String) async throws -> StoredDocument? {
        try DocumentRules.check(key: key)
        guard let record = try file.read().first(where: { $0.key == key }) else { return nil }
        // The file can be intact around a damaged value. The game may still replace or delete it.
        guard let value = try? RawJSON(validating: record.value) else { throw PlayError("storage_unavailable") }
        return StoredDocument(meta: record.meta, value: value)
    }

    public func set(_ key: String, _ value: RawJSON, revision: String?) async throws -> DocumentMeta {
        try DocumentRules.check(key: key)
        if let revision { try DocumentRules.check(revision: revision) }
        let bytes = try DocumentRules.bytes(of: value)
        // The size counts compact text, so that is what the file gets.
        let value = bytes == value.byteCount ? value : try JSONValue(value).raw
        let record = DocumentFile.Record(
            key: key, revision: UUID().uuidString.lowercased(), bytes: bytes,
            updatedAt: now().formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)), value: value.text
        )
        return try file.change { records in
            let place = records.firstIndex { $0.key == key }
            guard place.map({ records[$0].revision }) == revision else { throw PlayError("conflict") }
            let others = records.reduce(0) { $0 + $1.bytes } - (place.map { records[$0].bytes } ?? 0)
            guard place != nil || records.count < DocumentRules.maxKeys,
                  others + record.bytes <= DocumentRules.maxBucketBytes else { throw PlayError("quota_exceeded") }
            if let place { records[place] = record } else { records.append(record) }
            return record.meta
        }
    }

    public func delete(_ key: String, revision: String) async throws {
        try DocumentRules.check(key: key)
        try DocumentRules.check(revision: revision)
        try file.change { records in
            guard let place = records.firstIndex(where: { $0.key == key }), records[place].revision == revision else {
                throw PlayError("conflict")
            }
            records.remove(at: place)
        }
    }
}

/// The solo save as one file with the game's JSON in it.
public actor DeviceSoloSave: SoloSaveStore {
    /// A game that is opened again at once reads while the last session still writes. It waits
    /// for that write, because it would otherwise go on from the save before.
    private static let lock = NSLock()

    private let file: URL

    public init(directory: URL, bucket: String) {
        file = directory.appendingPathComponent(SHA256Digest.hex(Data(bucket.utf8)) + ".solo")
    }

    /// Nil when there is no save, or when the file does not hold one.
    public func load() async -> RawJSON? {
        guard let data = Self.lock.withLock({ try? Data(contentsOf: file) }) else { return nil }
        return try? RawJSON(validating: String(decoding: data, as: UTF8.self), maxDepth: .max)
    }

    /// A save that cannot be written only costs progress after a restart, so the game goes on.
    public func store(_ save: RawJSON) async {
        let data = Data(save.text.utf8)
        Self.lock.withLock { try? AtomicFile.write(data, to: file) }
    }

    public func clear() async {
        Self.lock.withLock { try? FileManager.default.removeItem(at: file) }
    }
}
