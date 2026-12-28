import Foundation

/// Describes one build of a game: which files it has, and the encrypted archive on the CDN
/// that holds them. The release's `sha256` is the digest of this description, so whoever has
/// checked it can trust everything in it.
public struct GameArchive: Sendable, Equatable {
    /// Paths are relative to the folder with `index.html`. The bytes of all files lie in the
    /// archive one after the other, in this order.
    public struct File: Sendable, Equatable, Codable {
        public let path: String
        public let bytes: Int

        public init(path: String, bytes: Int) {
            self.path = path
            self.bytes = bytes
        }
    }

    /// As the server wrote it, because the digest covers every character.
    public let url: String
    public let fileID: String
    /// Size and SHA-256 of the archive as it is on the CDN.
    public let size: Int
    public let sha256: String
    /// 64 hex digits. The text itself is the password, not the bytes it stands for.
    public let key: String
    public let files: [File]

    public init(url: String, fileID: String, size: Int, sha256: String, key: String, files: [File]) {
        self.url = url
        self.fileID = fileID
        self.size = size
        self.sha256 = sha256
        self.key = key
        self.files = files
    }

    /// Bytes of all files together.
    var plainBytes: Int { files.reduce(0) { $0 + $1.bytes } }

    /// The digest that a release has for this description.
    var digest: String { SHA256Digest.hex(canonicalJSON) }

    /// What `JSON.stringify` writes on the server, byte for byte. No encoder of Foundation does.
    var canonicalJSON: Data {
        func text(_ value: String) -> String { "\"\(JSONString(value).escaped)\"" }
        let list = files.map { "{\"path\":\(text($0.path)),\"bytes\":\($0.bytes)}" }.joined(separator: ",")
        return Data(("{\"url\":\(text(url)),\"file_id\":\(text(fileID)),\"size\":\(size),\"sha256\":\(text(sha256)),"
            + "\"key\":\(text(key)),\"files\":[\(list)]}").utf8)
    }

    /// - Throws: when no honest server would have sent this.
    func validate() throws {
        let bytes = try Self.validate(files)
        guard size > bytes, size <= bytes + ArchiveFormat.maximumOverhead,
              SHA256Digest.isValid(sha256), ArchiveFormat.isKey(key) else { throw PlayError("wrong_release") }
    }
}

extension GameArchive: Decodable {
    private enum CodingKeys: String, CodingKey {
        case url, size, sha256, key, files
        case fileID = "file_id"
        /// How the key reads for a decoder that converts snake case, like the app's.
        case convertedFileID = "fileId"
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        url = try values.decode(String.self, forKey: .url)
        fileID = try values.decodeIfPresent(String.self, forKey: .convertedFileID) ?? values.decode(String.self, forKey: .fileID)
        size = try values.decode(Int.self, forKey: .size)
        sha256 = try values.decode(String.self, forKey: .sha256)
        key = try values.decode(String.self, forKey: .key)
        files = try values.decode([File].self, forKey: .files)
    }
}

extension GameArchive {
    /// What the server accepts as one build.
    public enum Limits {
        public static let files = 2048
        /// All files of a game together.
        public static let bytes = 512 << 20
        /// In UTF-16 units, as JavaScript counts.
        public static let path = 256
    }

    /// The rules for the files of a build, the same as on the server.
    /// - Returns: the bytes of all files together.
    @discardableResult
    static func validate(_ files: [File]) throws -> Int {
        guard let first = files.first, files.count <= Limits.files, first.bytes > 0,
              first.path == "index.html" || (first.path == "game.js" && files.count == 1) else { throw PlayError("wrong_release") }
        var known: Set<[UInt8]> = []
        var total = 0
        for file in files {
            // Swift takes different spellings of é for the same text. The server does not.
            guard isValid(path: file.path), known.insert(Array(file.path.utf8)).inserted,
                  (0 ... Limits.bytes).contains(file.bytes), total + file.bytes <= Limits.bytes else { throw PlayError("wrong_release") }
            total += file.bytes
        }
        return total
    }

    private static func isValid(path: String) -> Bool {
        // Bytes, because a combining mark after a slash would hide it from `Character`.
        path.utf16.count <= Limits.path
            && !path.utf8.contains { $0 < 0x20 || #"\?#%:"#.utf8.contains($0) }
            && path.utf8.split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
            .allSatisfy { !$0.isEmpty && !$0.elementsEqual(".".utf8) && !$0.elementsEqual("..".utf8) }
    }
}
