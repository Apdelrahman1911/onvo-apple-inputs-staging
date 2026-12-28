import Foundation

/// The checks that the web client and the server make, done on the phone before anything is sent.
/// The files are only read here. They run nowhere but in the isolated player.
enum GameImport {
    /// Folders and hidden files count too, although they are left out.
    private static let archiveEntries = 4096

    /// A little more than the files, for the directory of an archive that packs nothing.
    static func archiveBytes(_ limits: GameLimits.Build) -> Int { limits.bytes + 4 * 1024 * 1024 }

    /// - Parameter isCancelled: is asked between the pieces, because unpacking can take a while.
    static func archive(_ archive: URL, fileName: String, into folder: ImportFolder, limits: GameLimits.Build,
                        inflate: ZipReader.Inflate, isCancelled: @escaping () -> Bool = { false }) throws -> ImportedGame {
        // The system reads the parts that are needed and forgets them again.
        guard let data = try? Data(contentsOf: archive, options: .mappedIfSafe) else { throw ImportProblem.access }
        guard data.count <= archiveBytes(limits) else { throw tooLarge(limits) }
        let zip = try ZipReader(data)
        guard zip.entries.count <= archiveEntries else { throw tooLarge(limits) }
        var intake = FileIntake(limits)
        // The claimed sizes count first. An archive that claims too much is never unpacked.
        let wanted = try zip.entries.filter { try intake.accepts($0.path, size: $0.countedSize) }
        let files = try wanted.map { entry in
            let place = folder.place()
            try zip.unpack(entry, to: place, inflate: inflate, isCancelled: isCancelled)
            return GameFile(path: entry.path, bytes: entry.size, url: place)
        }
        return try website(files, source: .archive, fileName: fileName, folder: folder, limits: limits)
    }

    /// An exported folder or an unpacked archive. A folder around everything is taken off.
    static func website(_ files: [GameFile], source: ImportedGame.Source, fileName: String, folder: ImportFolder,
                        limits: GameLimits.Build) throws -> ImportedGame {
        let index = "index.html"
        let files = files.sorted { $0.path < $1.path }
        guard let entry = files.first(where: { file in
            file.path == index || file.path.hasSuffix("/" + index)
                && files.allSatisfy { $0.path.hasPrefix(file.path.dropLast(index.count)) }
        }) else { throw ImportProblem.noEntry }
        guard try EntryFile(entry.url).isPage else { throw ImportProblem.entryIsNotHTML }

        let outside = entry.path.count - index.count
        let ordered = ([entry] + files.filter { $0 != entry }).map {
            GameFile(path: String($0.path.dropFirst(outside)), bytes: $0.bytes, url: $0.url)
        }
        let game = ImportedGame(ordered, source: source, fileName: fileName, folder: folder)
        try game.check(limits)
        return game
    }

    static func page(_ file: URL, bytes: Int, fileName: String, folder: ImportFolder, limits: GameLimits.Build) throws -> ImportedGame {
        try website([GameFile(path: "index.html", bytes: bytes, url: file)], source: .page, fileName: fileName, folder: folder, limits: limits)
    }

    static func script(_ file: URL, bytes: Int, fileName: String, folder: ImportFolder, limits: GameLimits.Build) throws -> ImportedGame {
        let game = ImportedGame([GameFile(path: "game.js", bytes: bytes, url: file)], source: .script, fileName: fileName, folder: folder)
        try game.check(limits)
        guard try EntryFile(file).isScript else { throw ImportProblem.notAGameScript }
        return game
    }

    static func tooLarge(_ limits: GameLimits.Build) -> ImportProblem { limits == .request ? .tooLargeNow : .tooLarge }

    static func isPath(_ path: String) -> Bool {
        path.apiLength <= GameLimits.filePath
            && !path.unicodeScalars.contains { "\\?#%:".unicodeScalars.contains($0) || $0.value < 32 }
            && !path.split(separator: "/", omittingEmptySubsequences: false).contains { ["", ".", ".."].contains($0) }
    }

    /// A first name for the game, from the name of its file. Empty when that says nothing.
    static func suggestedTitle(for fileName: String) -> String {
        let name = fileName as NSString
        let ending = name.pathExtension.lowercased()
        let plain = ["zip", "html", "htm", "js", "mjs"].contains(ending) ? name.deletingPathExtension : fileName
        let title = plain.split { " -_".contains($0) }.joined(separator: " ")
        let isGeneric = ["index", "game", "dist", "build", "export", "archive", "bundle", "out", "www", "web"].contains(title.lowercased())
        return isGeneric ? "" : title.trimmed(to: GameLimits.title)
    }
}

/// Counts files before they are read or unpacked.
struct FileIntake {
    private let limits: GameLimits.Build
    private var seen: Set<String> = []
    private var bytes = 0

    init(_ limits: GameLimits.Build) { self.limits = limits }

    /// `false` means "leave it out": folders, hidden files, and the extras that a Mac adds.
    mutating func accepts(_ path: String, size: Int) throws -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        let isHidden = parts.contains { $0.hasPrefix("__MACOSX") || ($0.hasPrefix(".") && $0 != "." && $0 != "..") }
        if path.hasSuffix("/") || isHidden { return false }
        guard GameImport.isPath(path), seen.insert(path).inserted else { throw ImportProblem.badPath }
        // Both numbers come from a stranger. A sum of them must not overflow.
        guard size >= 0, size <= limits.bytes else { throw GameImport.tooLarge(limits) }
        bytes += size
        if seen.count > GameLimits.files || bytes > limits.bytes { throw GameImport.tooLarge(limits) }
        return true
    }
}

/// A first look at the file a game starts with. It may be very large, so its bytes are
/// searched where they lie and never become a `String`.
struct EntryFile {
    private let data: Data

    init(_ file: URL) throws {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { throw ImportProblem.access }
        self.data = data
    }

    /// Text with at least one tag, as in `<[a-z][\w:-]*(\s|/?>)`.
    var isPage: Bool {
        data.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress, memchr(start, 0, bytes.count) == nil else { return false }
            var at = 0
            while at < bytes.count, let found = memchr(start + at, Int32(UInt8(ascii: "<")), bytes.count - at) {
                at = start.distance(to: UnsafeRawPointer(found)) + 1
                guard at < bytes.count, Self.isLetter(bytes[at]) else { continue }
                var end = at
                while end < bytes.count, Self.isWord(bytes[end]) || bytes[end] == UInt8(ascii: ":") || bytes[end] == UInt8(ascii: "-") { end += 1 }
                guard end < bytes.count else { return false }
                if Self.isSpace(bytes[end]) || bytes[end] == UInt8(ascii: ">") { return true }
                if bytes[end] == UInt8(ascii: "/"), end + 1 < bytes.count, bytes[end + 1] == UInt8(ascii: ">") { return true }
            }
            return false
        }
    }

    /// A browser script that declares `OnvoGame` and has a `mount`.
    var isScript: Bool {
        let declares = has("OnvoGame") { range in
            var before = range.lowerBound, after = range.upperBound
            while before > data.startIndex, Self.isSpace(data[before - 1]) { before -= 1 }
            while after < data.endIndex, Self.isSpace(data[after]) { after += 1 }
            guard before < range.lowerBound, after < data.endIndex, data[after] == UInt8(ascii: "=") else { return false }
            return ["var", "let", "const"].contains { data[..<before].suffix($0.utf8.count).elementsEqual($0.utf8) }
        }
        return declares && has("mount") { range in
            (range.lowerBound == data.startIndex || !Self.isWord(data[range.lowerBound - 1]))
                && (range.upperBound == data.endIndex || !Self.isWord(data[range.upperBound]))
        }
    }

    private func has(_ word: String, where fits: (Range<Data.Index>) -> Bool) -> Bool {
        let word = Data(word.utf8)
        var rest = data.startIndex ..< data.endIndex
        while let range = data.range(of: word, in: rest) {
            if fits(range) { return true }
            rest = range.upperBound ..< data.endIndex
        }
        return false
    }

    private static func isLetter(_ byte: UInt8) -> Bool { (65...90).contains(byte) || (97...122).contains(byte) }
    private static func isWord(_ byte: UInt8) -> Bool { isLetter(byte) || (48...57).contains(byte) || byte == UInt8(ascii: "_") }
    private static func isSpace(_ byte: UInt8) -> Bool { byte == 32 || (9...13).contains(byte) }
}
