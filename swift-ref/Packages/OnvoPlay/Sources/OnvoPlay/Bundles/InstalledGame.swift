import Foundation

/// The files of one game, checked and open. They stay readable while this lives, and the store
/// does not remove them meanwhile.
public final class InstalledGame: Sendable {
    let list: [GameArchive.File]
    /// All files one after the other. Their names never reach the file system, which has rules
    /// of its own for letters, length and folders.
    private let content: ReadableFile
    /// Where each file lies in `content`. The key is the UTF-8 of the path, because two paths
    /// that Swift takes for the same text are still two files.
    private let places: [[UInt8]: Range<Int>]

    init(_ list: [GameArchive.File], in content: ReadableFile) throws {
        var places: [[UInt8]: Range<Int>] = [:], start = 0
        for file in list {
            places[Array(file.path.utf8)] = start ..< start + file.bytes
            start += file.bytes
        }
        guard start == content.size else { throw PlayError("wrong_release") }
        self.list = list
        self.content = content
        self.places = places
    }

    /// Opens files that lie one after the other, in the order of the list, in the file at `url`.
    public convenience init(_ list: [GameArchive.File], contentAt url: URL) throws {
        try self.init(list, in: ReadableFile(url))
    }

    /// A game that is one script instead of a website.
    var isScript: Bool { list.first?.path == "game.js" }

    // MARK: Requests

    /// The address of the folder with the game's files. The host is made up.
    public static let folder = URL(string: "onvo-game://game/")!

    /// The answer to a request of the page, or nil when there is no such file.
    /// - Parameter range: the header of that name.
    public func answer(to url: URL, range: String? = nil) -> GameFileAnswer? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
              parts.scheme == Self.folder.scheme, parts.host == Self.folder.host, parts.port == nil,
              // Games put a version or the time behind a name, to get around caches.
              let path = parts.percentEncodedPath.dropFirst().removingPercentEncoding,
              let place = places[Array(path.utf8)] else { return nil }
        return GameFileAnswer(type: MediaType.of(path: path), place: place, range: range, content: content)
    }
}

/// What a page gets for a file: a status, headers, and a piece of the file.
public struct GameFileAnswer: Sendable {
    public let status: Int
    public let headers: [String: String]
    /// Bytes that follow the headers.
    public let count: Int
    private let start: Int
    private let content: ReadableFile

    fileprivate init(type: String, place: Range<Int>, range: String?, content: ReadableFile) {
        var headers = [
            "Content-Type": type,
            "Accept-Ranges": "bytes",
            // The sandbox gives the page the origin "null". With these it may use its own files
            // everywhere: as modules, as fonts, and for pictures it draws from.
            "Access-Control-Allow-Origin": "null",
            "Access-Control-Allow-Credentials": "true",
            "Access-Control-Expose-Headers": "Content-Length, Content-Range, Accept-Ranges",
            // A file that is ever opened as a page of its own is as locked up as the game.
            "Content-Security-Policy": "sandbox",
            "Cache-Control": "max-age=86400",
        ]
        let part: Range<Int>
        switch ByteRange(range, of: place.count) {
        case .whole:
            status = 200
            part = place
        case .part(let bytes):
            status = 206
            part = place.lowerBound + bytes.lowerBound ..< place.lowerBound + bytes.upperBound
            headers["Content-Range"] = "bytes \(bytes.lowerBound)-\(bytes.upperBound - 1)/\(place.count)"
        case .outside:
            status = 416
            part = place.prefix(0)
            headers["Content-Range"] = "bytes */\(place.count)"
        }
        headers["Content-Length"] = String(part.count)
        self.headers = headers
        self.content = content
        start = part.lowerBound
        count = part.count
    }

    /// The next piece after `sent` bytes, read off the caller's actor. Large files go piece by piece.
    public func chunk(after sent: Int) async throws -> Data {
        try Data(content.read(at: start + sent, count: min(count - sent, 1 << 19)))
    }
}

/// The `Range` header of RFC 9110. Several ranges in one request may be answered with everything.
private enum ByteRange {
    case whole
    case part(Range<Int>)
    case outside

    init(_ header: String?, of count: Int) {
        self = .whole
        guard let header, header.lowercased().hasPrefix("bytes=") else { return }
        let bounds = header.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false)
        guard bounds.count == 2, bounds.allSatisfy({ $0.utf8.allSatisfy(JSONByte.isDigit) }) else { return }
        switch (Int(bounds[0]), Int(bounds[1])) {
        case (let first?, nil) where bounds[1].isEmpty:
            self = first < count ? .part(first ..< count) : .outside
        case (let first?, let last?) where first <= last:
            self = first < count ? .part(first ..< min(last, count - 1) + 1) : .outside
        case (nil, let length?) where bounds[0].isEmpty:
            self = length > 0 && count > 0 ? .part(max(0, count - length) ..< count) : .outside
        default: break
        }
    }
}

/// Types by file extension. The first group is the list of the browser player.
enum MediaType {
    private static let types = [
        "js": "text/javascript; charset=utf-8", "mjs": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8",
        "json": "application/json", "wasm": "application/wasm",
        "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "svg": "image/svg+xml", "webp": "image/webp",
        "gif": "image/gif", "avif": "image/avif",
        "mp3": "audio/mpeg", "ogg": "audio/ogg", "wav": "audio/wav", "m4a": "audio/mp4", "mp4": "video/mp4", "webm": "video/webm",
        "woff": "font/woff", "woff2": "font/woff2", "ttf": "font/ttf", "otf": "font/otf",
        "glb": "model/gltf-binary", "gltf": "model/gltf+json",

        "html": "text/html; charset=utf-8", "txt": "text/plain; charset=utf-8", "xml": "application/xml",
        "aac": "audio/aac", "flac": "audio/flac", "opus": "audio/ogg", "oga": "audio/ogg", "ogv": "video/ogg",
        "m4v": "video/mp4", "mov": "video/quicktime", "ico": "image/x-icon", "bmp": "image/bmp",
    ]

    static func of(path: String) -> String {
        guard let dot = path.lastIndex(of: "."), let type = types[path[path.index(after: dot)...].lowercased()] else {
            return "application/octet-stream"
        }
        return type
    }
}
