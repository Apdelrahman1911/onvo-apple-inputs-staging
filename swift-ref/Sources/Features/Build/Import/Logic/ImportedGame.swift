import Foundation

/// Why files can not become a build. Each case has a text of its own.
enum ImportProblem: String, Error, Sendable, CaseIterable {
    /// Too many files, or too large after unpacking.
    case tooLarge
    /// It would fit a newer server than the one that answers.
    case tooLargeNow
    case badPath
    case scriptTooLarge
    case notAGameScript
    case badArchive
    case unsupportedFile
    case noEntry
    case entryIsNotHTML
    /// The file could not be read, for example because it is still in iCloud.
    case access
    /// The phone is full.
    case space
    /// The files fit, but the request with them would not.
    case request

    var textKey: String { "studio.upload.error." + rawValue }

    /// - Parameter error: from copying, unpacking or packing.
    init(writing error: any Error) {
        let plain = error as NSError
        let isFull = plain.domain == NSCocoaErrorDomain && plain.code == CocoaError.fileWriteOutOfSpace.rawValue
            || plain.domain == NSPOSIXErrorDomain && [ENOSPC, EDQUOT].contains(Int32(plain.code))
        if isFull {
            self = .space
        } else if let under = plain.userInfo[NSUnderlyingErrorKey] as? NSError {
            self = ImportProblem(writing: under)
        } else {
            self = .access
        }
    }
}

/// The app's own copy of one file of a game.
struct GameFile: Sendable, Equatable {
    /// Relative to the folder with `index.html`.
    let path: String
    let bytes: Int
    let url: URL
}

/// Where the copies of one import lie. A game can have 512 MiB, so it is never in memory as a
/// whole. The folder goes away together with the last one who uses it.
final class ImportFolder: Sendable {
    let url: URL

    /// All imports of this launch.
    private static let launch = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
    private static let root = FileManager.default.temporaryDirectory.appendingPathComponent("game-imports", isDirectory: true)

    init() throws {
        url = Self.launch.appendingPathComponent(UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            throw ImportProblem(writing: error)
        }
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    /// An address for one more file. Names from outside never become names on this disk.
    func place() -> URL { url.appendingPathComponent(UUID().uuidString) }

    /// Removes what is left of earlier launches that ended in the middle of an import.
    static func clean() {
        let old = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for folder in old where folder.lastPathComponent != launch.lastPathComponent { try? FileManager.default.removeItem(at: folder) }
    }
}

/// A game that passed every check and can be sent.
struct ImportedGame: Sendable, Equatable {
    enum Source: Sendable { case archive, folder, page, script }

    /// `index.html` first, or a script alone.
    let files: [GameFile]
    let source: Source
    /// As the person knows it, such as "Night run.zip". Shown as text only.
    let fileName: String
    let size: GameSize
    /// Holds the files.
    let folder: ImportFolder

    init(_ files: [GameFile], source: Source, fileName: String, folder: ImportFolder) {
        self.files = files
        self.source = source
        self.fileName = fileName
        self.folder = folder
        size = GameSize(files)
    }

    static func == (a: ImportedGame, b: ImportedGame) -> Bool { a.folder === b.folder && a.files == b.files }

    func check(_ limits: GameLimits.Build) throws {
        guard size.total <= limits.bytes else { throw limits == .request ? ImportProblem.tooLargeNow : .tooLarge }
        if source == .script, size.total > limits.scriptBytes { throw ImportProblem.scriptTooLarge }
    }
}

extension GameUpload {
    /// Reads the files for a server that wants them in the request. They are small enough for that.
    /// - Throws: `ImportProblem.request` when the body would be larger than the server reads.
    init(_ game: ImportedGame) throws {
        try game.check(.request)
        func data(_ file: GameFile) throws -> Data {
            do { return try Data(contentsOf: file.url) } catch { throw ImportProblem.access }
        }
        guard let entry = game.files.first else { throw ImportProblem.noEntry }
        let main = try data(entry)
        if game.source == .script {
            guard let text = String(data: main, encoding: .utf8) else { throw ImportProblem.notAGameScript }
            self = .script(text)
        } else {
            // Like a browser does it: a broken byte becomes a replacement character.
            self = .website(html: String(decoding: main, as: UTF8.self),
                            assets: try game.files.dropFirst().map { Asset(path: $0.path, data: try data($0)) })
        }
        // Quotes and other signs grow in JSON, so the size of the files says too little.
        guard try JSONEncoder().encode(self).count <= GameLimits.requestBytes else { throw ImportProblem.request }
    }
}

/// What a build is made of. The server never tells, so it is counted before the upload.
struct GameSize: Sendable, Hashable {
    enum Part: String, CaseIterable, Sendable { case entry, code, images, models, audio, otherFiles }

    private(set) var bytes: [Part: Int] = [:]
    /// Files next to the entry page.
    let assets: Int
    var total: Int { bytes.values.reduce(0, +) }
    /// The parts that are there, the largest first.
    var parts: [(part: Part, bytes: Int)] {
        Part.allCases.compactMap { part in bytes[part].flatMap { $0 > 0 ? (part, $0) : nil } }.sorted { $0.bytes > $1.bytes }
    }

    init(_ files: [GameFile]) {
        assets = max(0, files.count - 1)
        for (index, file) in files.enumerated() {
            bytes[index == 0 ? .entry : Self.part(of: file.path), default: 0] += file.bytes
        }
    }

    static func part(of path: String) -> Part {
        switch (path as NSString).pathExtension.lowercased() {
        case "png", "jpg", "jpeg", "gif", "webp", "svg", "avif", "ktx", "ktx2", "basis": .images
        case "glb", "gltf", "obj", "fbx", "usdz": .models
        case "mp3", "wav", "ogg", "opus", "aac", "m4a", "flac": .audio
        case "js", "mjs", "wasm", "css", "htm", "html", "glsl": .code
        default: .otherFiles
        }
    }
}
