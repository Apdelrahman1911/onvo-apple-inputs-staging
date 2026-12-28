import Foundation

/// A game that is ready to upload: its archive on disk, and what the server wants to know
/// about it. Packing the same files again gives another key and another archive, so keep
/// this until the upload is over.
public struct PackedGame: Sendable, Equatable, Codable {
    /// One file of the game and where its bytes are now.
    public struct Source: Sendable {
        /// Relative to the folder with `index.html`.
        public let path: String
        public let file: URL

        public init(path: String, file: URL) {
            self.path = path
            self.file = file
        }
    }

    public let files: [GameArchive.File]
    public let size: Int
    public let sha256: String
    /// Opens the archive. It goes to the server with the finished upload and nowhere else.
    public let key: String

    /// The server compares the key with this when the upload is finished.
    public var keySHA256: String { SHA256Digest.hex(Data(key.utf8)) }

    /// Packs the files off the caller's actor.
    /// - Parameters:
    ///   - sources: `index.html` first, or `game.js` alone.
    ///   - archive: a new file. It is removed again when this fails.
    public static func pack(_ sources: [Source], to archive: URL,
                            progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> PackedGame {
        func random(_ count: Int) -> [UInt8] { (0 ..< count).map { _ in .random(in: .min ... .max) } }
        return try pack(sources, to: archive, key: SHA256Digest.hex(encoding: random(32)),
                        salt: random(ArchiveFormat.saltBytes), progress: progress)
    }

    static func pack(_ sources: [Source], to archive: URL, key: String, salt: [UInt8],
                     progress: (Double) -> Void = { _ in }) throws -> PackedGame {
        let files = try sources.map { try GameArchive.File(path: $0.path, bytes: ReadableFile($0.file).size) }
        guard (try? GameArchive.validate(files)) != nil else { throw PlayError.validationFailed }
        do {
            let output = try WritableFile(archive)
            var digest = SHA256Hasher()
            try ArchiveFile.pack(zip(sources, files).map { ($0.file, $1.bytes) }, key: key, salt: salt, to: output,
                                 digest: &digest, progress: progress)
            try output.finish()
            return PackedGame(files: files, size: output.count, sha256: digest.finalize(), key: key)
        } catch {
            try? FileManager.default.removeItem(at: archive)
            throw error
        }
    }
}
