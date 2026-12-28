import Foundation

/// All documents of one bucket in one file, so a change is either complete or did not happen.
struct DocumentFile {
    struct Record: Codable {
        var key: String
        var revision: String
        var bytes: Int
        var updatedAt: String
        var value: String

        var meta: DocumentMeta { DocumentMeta(key: key, revision: revision, bytes: bytes, updatedAt: updatedAt) }
    }

    private struct Content: Codable {
        var documents: [Record]
    }

    /// Two sessions of the same game can overlap while one closes. Changes read, decide and
    /// write under this lock, so neither can undo the other's.
    private static let lock = NSLock()

    let url: URL

    init(directory: URL, bucket: String) {
        // A bucket name is free text. Its digest is a safe name of fixed length.
        url = directory.appendingPathComponent(SHA256Digest.hex(Data(bucket.utf8)) + ".documents")
    }

    func read() throws -> [Record] { try Self.lock.withLock { try load() } }

    func change<Result>(_ decide: (inout [Record]) throws -> Result) throws -> Result {
        try Self.lock.withLock {
            var records = try load()
            let result = try decide(&records)
            do {
                try AtomicFile.write(JSONEncoder().encode(Content(documents: records)), to: url)
            } catch {
                throw PlayError("storage_unavailable")
            }
            return result
        }
    }

    private func load() throws -> [Record] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            guard FileManager.default.fileExists(atPath: url.path) else { return [] }
            // For example before the first unlock after a restart. The documents are still there.
            throw PlayError("storage_unavailable")
        }
        if let content = try? JSONDecoder().decode(Content.self, from: data) { return content.documents }
        // Damage would otherwise lock the player out for good. The file is set aside, not deleted.
        let damaged = url.appendingPathExtension("damaged")
        try? FileManager.default.removeItem(at: damaged)
        do { try FileManager.default.moveItem(at: url, to: damaged) } catch { throw PlayError("storage_unavailable") }
        return []
    }
}
